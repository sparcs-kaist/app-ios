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
  /// The release the tiles last came from, and when. What goes with them needn't ask for it again.
  private var latest: (manifest: CampusMapManifestDTO, date: Date)?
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

  public func savedLandmarks() -> [CampusLandmark] {
    guard let files = savedManifest()?.files,
          let list = files[CampusMapManifestDTO.landmarks].flatMap(savedFile),
          let data = try? Data(contentsOf: list),
          let landmarks = try? JSONDecoder().decode([CampusLandmarkDTO].self, from: data) else { return [] }
    let names = Self.models(of: landmarks) + Self.light(of: landmarks, in: files)
    let saved = names.reduce(into: [String: URL]()) { saved, name in saved[name] = files[name].flatMap(savedFile) }
    return Self.landmarks(landmarks, from: saved)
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
        latest = (release.manifest, .now)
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

  public func fetchLandmarks(withLight: Bool) async throws -> [CampusLandmark] {
    let files = try await recentManifest().files
    // Not every release has them.
    guard let list = files[CampusMapManifestDTO.landmarks] else { return [] }
    let landmarks = try JSONDecoder().decode([CampusLandmarkDTO].self, from: Data(contentsOf: try await localFile(list)))
    let names = Self.models(of: landmarks) + (withLight ? Self.light(of: landmarks, in: files) : [])
    return Self.landmarks(landmarks, from: await localFiles(names, of: files))
  }

  private static func models(of landmarks: [CampusLandmarkDTO]) -> [String] {
    landmarks.compactMap(\.packed)
  }

  /// Their own light, and the materials they share.
  private static func light(of landmarks: [CampusLandmarkDTO], in files: [String: CampusMapManifestDTO.File]) -> [String] {
    landmarks.flatMap { $0.rich?.files ?? [] } + files.keys.filter { $0.hasPrefix(CampusMapManifestDTO.materials) }
  }

  /// The landmarks whose model is among `files`, with whatever else of theirs is.
  private static func landmarks(_ landmarks: [CampusLandmarkDTO], from files: [String: URL]) -> [CampusLandmark] {
    let materials = files.reduce(into: [String: URL]()) { materials, file in
      guard file.key.hasPrefix(CampusMapManifestDTO.materials) else { return }
      materials[String(file.key.dropFirst(CampusMapManifestDTO.materials.count).prefix { $0 != "." })] = file.value
    }
    return landmarks.compactMap { landmark in
      landmark.packed.flatMap { files[$0] }.map { landmark.toModel(modelURL: $0, files: files, materials: materials) }
    }
  }

  /// Files of a release on this device, by name. One that can't be had is left out.
  private func localFiles(_ names: [String], of files: [String: CampusMapManifestDTO.File]) async -> [String: URL] {
    await withTaskGroup(of: (String, URL)?.self) { group in
      for name in Set(names) {
        guard let file = files[name] else { continue }
        group.addTask {
          do {
            return (name, try await self.localFile(file))
          } catch {
            logger.error("No \(name, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return nil
          }
        }
      }
      var found: [String: URL] = [:]
      for await case let (name, url)? in group { found[name] = url }
      return found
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
      if let file = try await recentManifest().files[CampusMapManifestDTO.busRoutes] {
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

  public func fetchDrive(from start: CampusRoute.Point, to end: CampusRoute.Point) async throws -> CampusRoute? {
    let graph = try await roadGraph()
    return await _Concurrency.Task.detached { graph.drive(from: start, to: end) }.value
  }

  /// The saved release's roads, if they are on this device, or else the active one's. Nobody waits for
  /// the server while the roads are here: `fetchTiles()` drops them once a release brings new ones.
  private func roadGraph() async throws -> CampusRoadGraph {
    if let roads { return try await roads.graph.value }
    let file: CampusMapManifestDTO.File
    if let saved = savedManifest()?.files[CampusMapManifestDTO.roads], savedFile(saved) != nil {
      file = saved
    } else if let active = try await currentRelease().manifest.files[CampusMapManifestDTO.roads] {
      file = active
    } else {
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

  public func fetchCafeteriaMenus(for places: [CampusPlace], on date: Date) async throws -> [CafeteriaMenu] {
    let menus = try await provider.request(.cafeteriaMenus(date: date)).map([CampusCafeteriaMenuDTO].self)
    return places.compactMap { place in
      menus.first { $0.cafeteria.id == place.cafeteriaID }?.toModel(placeID: place.id, date: date)
    }
    .filter { !$0.meals.isEmpty }
  }

  // MARK: - Release

  /// A release, and the response it came in unless it is the saved one.
  private struct Release {
    let manifest: CampusMapManifestDTO
    let response: Data?
  }

  /// The release of the tiles just fetched, else the active one.
  private func recentManifest() async throws -> CampusMapManifestDTO {
    if let latest, abs(latest.date.timeIntervalSinceNow) < 5 * 60 { return latest.manifest }
    return try await currentRelease().manifest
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

  /// A release file if it is on this device already.
  private func savedFile(_ file: CampusMapManifestDTO.File) -> URL? {
    let name = fileName(of: file)
    let url = directory.appending(path: name)
    guard FileManager.default.fileExists(atPath: url.path) else { return nil }
    servedFiles.insert(name)
    return url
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
