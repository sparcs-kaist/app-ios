//
//  CampusMapRepository.swift
//  BuddyData
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import CryptoKit
import Foundation
import BuddyDomain
import os

@preconcurrency
import Moya

private let logger = Logger(subsystem: "org.sparcs.soap", category: "CampusMap")

public actor CampusMapRepository: CampusMapRepositoryProtocol {
  /// Downloads a file somewhere temporary and says where.
  public typealias Download = @Sendable (URL) async throws -> URL

  private let provider: MoyaProvider<CampusMapTarget>
  private let directory: URL
  private let download: Download
  /// The map and the style previews ask for the same files at once; they share one download.
  private var downloads: [String: _Concurrency.Task<URL, Error>] = [:]
  private var release: _Concurrency.Task<Release, Error>?
  /// The roads directions are found on, kept once read, and the hash of the file they came from.
  private var roads: (hash: String, graph: _Concurrency.Task<CampusRoadGraph, Error>)?
  /// Names of the release files handed out since launch.
  private var servedFiles: Set<String> = []

  public init(
    provider: MoyaProvider<CampusMapTarget>,
    directory: URL = .cachesDirectory.appending(path: "CampusMap", directoryHint: .isDirectory),
    download: @escaping Download = CampusMapRepository.download
  ) {
    self.provider = provider
    self.directory = directory
    self.download = download
  }

  // MARK: - Saved map

  public func savedMap() -> (tiles: CampusMapTiles, places: [CampusPlace])? {
    guard let manifest = savedManifest(),
          let file = manifest.files[CampusMapManifestDTO.tiles],
          let places = savedPlaces() else { return nil }
    let name = fileName(of: file)
    let url = directory.appending(path: name)
    guard FileManager.default.fileExists(atPath: url.path),
          let tiles = try? tiles(of: manifest, at: url) else { return nil }
    servedFiles.insert(name)
    return (tiles, places)
  }

  // MARK: - Requests

  public func fetchTiles() async throws -> CampusMapTiles {
    let release = try await currentRelease()
    if roads?.hash != release.manifest.files[CampusMapManifestDTO.roads]?.sha256 { roads = nil }
    do {
      let tiles = try await tiles(of: release.manifest)
      // Saved only now that its tiles are here, so the saved release always has a map to show.
      if let response = release.response {
        save(response, as: Self.manifestFile)
        removeFiles(notIn: release.manifest)
      }
      return tiles
    } catch {
      guard release.response != nil, let manifest = savedManifest() else { throw error }
      logger.notice("Staying on the saved map release: \(error.localizedDescription, privacy: .public)")
      return try await tiles(of: manifest)
    }
  }

  /// The places; without a connection, the last ones seen.
  public func fetchPlaces() async throws -> [CampusPlace] {
    do {
      let response = try await provider.request(.places)
      let places = try response.map(CampusPlacesDTO.self).toModel()
      save(response.data, as: Self.placesFile)
      return places
    } catch {
      guard let places = savedPlaces() else { throw error }
      logger.notice("Using the saved places: \(error.localizedDescription, privacy: .public)")
      return places
    }
  }

  public func fetchLandmarks() async throws -> [CampusLandmark] {
    let files = try await currentRelease().manifest.files
    // Not every release has them.
    guard let list = files[CampusMapManifestDTO.landmarks] else { return [] }
    let landmarks = try JSONDecoder().decode([CampusLandmarkDTO].self, from: Data(contentsOf: try await localFile(list)))
    return await withTaskGroup(of: (Int, CampusLandmark)?.self) { group in
      for (index, landmark) in landmarks.enumerated() {
        guard let file = landmark.model.flatMap({ files[$0] }) else { continue }
        group.addTask {
          do {
            return (index, landmark.toModel(modelURL: try await self.localFile(file)))
          } catch {
            logger.error("No landmark \(landmark.id, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return nil
          }
        }
      }
      var loaded: [(Int, CampusLandmark)] = []
      for await landmark in group {
        if let landmark { loaded.append(landmark) }
      }
      return loaded.sorted { $0.0 < $1.0 }.map { $0.1 }
    }
  }

  public func fetchPlaceDetails(id: String) async throws -> CampusPlaceDetails {
    try await provider.request(.place(id: id)).map(CampusPlaceDetailsDTO.self).toModel()
  }

  public func fetchOLEVTimetable(places: [CampusPlace]) async throws -> OLEVTimetable? {
    let routes = try await provider.request(.busRoutes).map([BusRouteDTO].self)
    guard let route = routes.first(where: { $0.kind == "OLEV" }) else { return nil }

    // The timetable is worth having without the line; the map then joins the stops directly.
    var line: [OLEVTimetable.PathPoint] = []
    do {
      if let file = try await currentRelease().manifest.files[CampusMapManifestDTO.busRoutes] {
        let data = try Data(contentsOf: try await localFile(file))
        line = try JSONDecoder().decode(BusRouteLinesDTO.self, from: data).line(of: route.id)
      }
    } catch {
      logger.error("No line for the shuttle: \(error.localizedDescription, privacy: .public)")
    }
    return route.toModel(line: line, places: Dictionary(places.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }))
  }

  public func fetchWalks(from start: CampusRoute.Point, to ends: [CampusRoute.Point]) async throws -> [CampusRoute?] {
    let graph = try await roadGraph()
    // Off the actor: the search shouldn't hold up the rest of the map.
    return await _Concurrency.Task.detached { graph.walks(from: start, to: ends) }.value
  }

  /// The roads of the active release, asked for only until they are read.
  private func roadGraph() async throws -> CampusRoadGraph {
    if let roads { return try await roads.graph.value }
    guard let file = try await currentRelease().manifest.files[CampusMapManifestDTO.roads] else {
      throw CampusMapRepositoryError.incompleteRelease
    }
    // Another request may have started reading them meanwhile.
    if let roads { return try await roads.graph.value }
    let graph = _Concurrency.Task { [self] in
      let url = try await localFile(file)
      return try await _Concurrency.Task.detached { try CampusRoadGraph(data: Data(contentsOf: url)) }.value
    }
    roads = (file.sha256, graph)
    do {
      return try await graph.value
    } catch {
      if roads?.hash == file.sha256 { roads = nil }
      throw error
    }
  }

  public func fetchCafeteriaMenus(for places: [CampusPlace]) async throws -> [CafeteriaMenu] {
    let menus = try await provider.request(.cafeteriaMenus).map([CampusCafeteriaMenuDTO].self)
    return places.compactMap { place in
      menus.first { $0.cafeteria.id == place.cafeteriaID }?.toModel(placeID: place.id)
    }
    .filter { !$0.meals.isEmpty }
  }

  // MARK: - Release

  /// A release, and the response it came in unless it is the saved one.
  private struct Release {
    let manifest: CampusMapManifestDTO
    let response: Data?
  }

  /// The active release, asked for once at a time; without a connection, the saved one.
  private func currentRelease() async throws -> Release {
    if let release { return try await release.value }
    let task = _Concurrency.Task { try await loadRelease() }
    release = task
    defer { release = nil }
    return try await task.value
  }

  private func loadRelease() async throws -> Release {
    do {
      let response = try await provider.request(.manifest)
      return Release(manifest: try response.map(CampusMapManifestDTO.self), response: response.data)
    } catch {
      guard let manifest = savedManifest() else { throw error }
      logger.notice("Using the saved map release: \(error.localizedDescription, privacy: .public)")
      return Release(manifest: manifest, response: nil)
    }
  }

  private func tiles(of manifest: CampusMapManifestDTO) async throws -> CampusMapTiles {
    guard let file = manifest.files[CampusMapManifestDTO.tiles] else {
      throw CampusMapRepositoryError.incompleteRelease
    }
    return try tiles(of: manifest, at: try await localFile(file))
  }

  private func tiles(of manifest: CampusMapManifestDTO, at url: URL) throws -> CampusMapTiles {
    guard manifest.bounds.count == 4 else { throw CampusMapRepositoryError.incompleteRelease }
    return CampusMapTiles(
      fileURL: url,
      bounds: CampusMapTiles.Bounds(
        west: manifest.bounds[0], south: manifest.bounds[1], east: manifest.bounds[2], north: manifest.bounds[3]
      )
    )
  }

  // MARK: - Files

  private static let manifestFile = "manifest.json"
  private static let placesFile = "places.json"

  private func savedManifest() -> CampusMapManifestDTO? {
    saved(Self.manifestFile).flatMap { try? JSONDecoder().decode(CampusMapManifestDTO.self, from: $0) }
  }

  private func savedPlaces() -> [CampusPlace]? {
    saved(Self.placesFile).flatMap { try? JSONDecoder().decode(CampusPlacesDTO.self, from: $0) }?.toModel()
  }

  private func saved(_ name: String) -> Data? {
    try? Data(contentsOf: directory.appending(path: name))
  }

  /// Being unable to save is no reason to withhold what was just fetched.
  private func save(_ data: Data, as name: String) {
    do {
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      try data.write(to: directory.appending(path: name), options: .atomic)
    } catch {
      logger.error("Couldn't save \(name, privacy: .public): \(error.localizedDescription, privacy: .public)")
    }
  }

  /// Deletes the files of past releases, except those handed out since launch: a map on screen
  /// may still be reading them. The next launch gets those.
  private func removeFiles(notIn manifest: CampusMapManifestDTO) {
    let kept = Set(manifest.files.values.map(fileName)).union(servedFiles).union([Self.manifestFile, Self.placesFile])
    let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
    for file in files where !kept.contains(file.lastPathComponent) {
      try? FileManager.default.removeItem(at: file)
    }
  }

  private func fileName(of file: CampusMapManifestDTO.File) -> String {
    "\(file.sha256).\(file.url.pathExtension)"
  }

  /// A release file on this device. It is named by its hash, so one that is here is never stale.
  private func localFile(_ file: CampusMapManifestDTO.File) async throws -> URL {
    let name = fileName(of: file)
    let destination = directory.appending(path: name)
    servedFiles.insert(name)
    if FileManager.default.fileExists(atPath: destination.path) { return destination }
    if let running = downloads[file.sha256] { return try await running.value }

    let task = _Concurrency.Task { [download] in
      let temporary = try await download(file.url)
      defer { try? FileManager.default.removeItem(at: temporary) }
      let data = try Data(contentsOf: temporary, options: .mappedIfSafe)
      let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
      guard hash == file.sha256 else { throw CampusMapRepositoryError.corruptedFile }
      try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
      try FileManager.default.moveItem(at: temporary, to: destination)
      return destination
    }
    downloads[file.sha256] = task
    defer { downloads[file.sha256] = nil }
    return try await task.value
  }

  public static let download: Download = { url in
    let (file, response) = try await URLSession.shared.download(from: url)
    if let status = (response as? HTTPURLResponse)?.statusCode, !(200...299).contains(status) {
      throw NetworkError.serverError(statusCode: status)
    }
    return file
  }
}

public enum CampusMapRepositoryError: Error {
  /// The release lacks a file, or doesn't say what its tiles cover.
  case incompleteRelease
  case corruptedFile
}
