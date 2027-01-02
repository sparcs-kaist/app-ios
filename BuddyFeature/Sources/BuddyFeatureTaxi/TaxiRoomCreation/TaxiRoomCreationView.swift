//
//  TaxiRoomCreationView.swift
//  soap
//
//  Created by Soongyu Kwon on 09/03/2025.
//

import Foundation
import SwiftUI
import BuddyDomain
import BuddyFeatureShared
import FirebaseAnalytics
import BuddyPreviewSupport
import os

private let logger = Logger(subsystem: "org.sparcs.soap", category: "TaxiRoomCreationView")

struct TaxiRoomCreationView: View {
  @State var viewModel: TaxiListViewModelProtocol
  @State var roomCreationViewModel = TaxiRoomCreationViewModel()
  @Environment(\.dismiss) private var dismiss

  @State private var title: String = ""
  @State private var showAlert: Bool = false
  @State private var alertMessage: String = ""
  @State private var alertTitle: String = ""
  /// Whether the group is being created, when it can't be created again or closed.
  @State private var isCreating: Bool = false
  /// Kept up to date while the form is open, as the time chosen can pass meanwhile.
  @State private var hasDepartureTimePassed: Bool = false
  /// The group was created but something about it wasn't saved, so the alert saying so closes this.
  @State private var closesAfterAlert: Bool = false

  init(viewModel: TaxiListViewModelProtocol = TaxiListViewModel()) {
    _viewModel = State(wrappedValue: viewModel)
  }

  var body: some View {
    NavigationStack {
      Form {
        if roomCreationViewModel.hasCheckFailed {
          Section {
            LoadFailedNote(String(localized: "Unable to check whether you can create a group.", bundle: .module)) {
              await checkBlockStatus()
            }
          }
        }

        Section {
          TaxiRoomRoutePicker(
            source: $viewModel.source,
            destination: $viewModel.destination,
            locations: viewModel.locations,
            findRoute: roomCreationViewModel.fetchRoute
          )

          TaxiFavoriteRoutes(
            source: $viewModel.source,
            destination: $viewModel.destination,
            locations: viewModel.locations,
            chipBackground: .tertiarySystemFill
          )
          .padding(.horizontal, -20)
          .listRowSeparator(.hidden)
        }

        Section(String(localized: "Title", bundle: .module)) {
          HStack {
            TextField(String(localized: "Title", bundle: .module), text: $title)
          }
        }

        Section {
          TaxiDepartureTimePicker(departureTime: $viewModel.roomDepartureTime)
          Picker(String(localized: "Capacity", bundle: .module), selection: $viewModel.roomCapacity) {
            ForEach(2...4, id: \.self) { number in
              Text("\(number) people", bundle: .module)
                .tag(number)
            }
          }
          Toggle(String(localized: "With Luggage", bundle: .module), isOn: $viewModel.hasCarrier)
        } footer: {
          if hasDepartureTimePassed || TimeZone.isAwayFromKorea {
            VStack(alignment: .leading, spacing: 4) {
              if hasDepartureTimePassed {
                Text("This departure time has passed. Choose a later one.", bundle: .module)
                  .foregroundStyle(.red)
              }
              if TimeZone.isAwayFromKorea {
                Text("The departure time is in Korea time.", bundle: .module)
              }
            }
          }
        }
      }
      .navigationTitle(String(localized: "New Group", bundle: .module))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(String(localized: "Cancel", bundle: .module), systemImage: "xmark", role: .close) {
            dismiss()
          }
          .disabled(isCreating)
        }

        ToolbarItem(placement: .confirmationAction) {
          Button(role: .confirm, action: create) {
            if isCreating {
              ProgressView()
                .tint(.white)
            } else {
              Label(String(localized: "Done", bundle: .module), systemImage: "arrow.up")
            }
          }
          .disabled(!isValid || isCreating)
        }
      }
    }
    .interactiveDismissDisabled(isCreating)
    .onAppear {
      // The list keeps the time from when it was first shown, or last chosen.
      if viewModel.roomDepartureTime <= Date() {
        viewModel.roomDepartureTime = .nextTaxiDepartureTime
      }
      if let randomTitle = Constants.taxiDefaultRoomNames.randomElement() {
        title = randomTitle
      }
    }
    .task {
      await checkBlockStatus()
    }
    .task(id: viewModel.roomDepartureTime) {
      let wait = viewModel.roomDepartureTime.timeIntervalSinceNow
      hasDepartureTimePassed = wait <= 0
      guard wait > 0, (try? await Task.sleep(for: .seconds(wait))) != nil else { return }
      hasDepartureTimePassed = true
    }
    .alert(alertTitle, isPresented: $showAlert, actions: {
      Button(String(localized: "Okay", bundle: .module), role: .close) {
        if closesAfterAlert { dismiss() }
      }
    }, message: {
      Text(alertMessage)
    })
    .analyticsScreen(name: "Taxi Room Creation", class: String(describing: Self.self))
  }
  
  private func checkBlockStatus() async {
    await roomCreationViewModel.fetchBlockStatus()
    switch roomCreationViewModel.blockStatus {
    case .notPaid:
      showAlert(title: String(localized: "Notice", bundle: .module), message: String(localized: "You have a group that hasn't been settled. Settle it before creating a new one.", bundle: .module))
    case .tooManyRooms:
      showAlert(title: String(localized: "Notice", bundle: .module), message: String(localized: "You're already in the maximum of 5 groups. Settle one before creating a new one.", bundle: .module))
    case .allow, .error:
      // The form says so itself when the check failed.
      break
    }
  }

  private func create() {
    guard !isCreating else { return }
    isCreating = true
    Task {
      defer { isCreating = false }
      do {
        let isComplete = try await viewModel.createRoom(title: title)
        await viewModel.fetchData()
        if isComplete {
          dismiss()
        } else {
          closesAfterAlert = true
          showAlert(
            title: String(localized: "Luggage Not Saved", bundle: .module),
            message: String(localized: "Your group was created, but your luggage couldn't be saved. You can set it again in the group's ride info.", bundle: .module)
          )
        }
      } catch {
        logger.error("Failed to create room: \(error.localizedDescription, privacy: .public)")
        showAlert(title: String(localized: "Error", bundle: .module), message: error.localizedDescription)
      }
    }
  }

  private func isTitleValid(_ title: String) -> Bool {
    guard let regex = Constants.taxiRoomNameRegex else { return false }
    return title.wholeMatch(of: regex) != nil
  }
  
  private func showAlert(title: String, message: String) {
    self.alertTitle = title
    self.alertMessage = message
    self.showAlert = true
  }

  var isValid: Bool {
    viewModel.source != nil
    && viewModel.destination != nil
    && !title.isEmpty
    && viewModel.source != viewModel.destination
    && !hasDepartureTimePassed
    && viewModel.roomDepartureTime > Date()
    && isTitleValid(title)
    && (roomCreationViewModel.blockStatus == .allow)
  }
}

#if DEBUG
#Preview {
  let state = TaxiListViewState.loaded(
    rooms: TaxiRoom.mockList,
    locations: TaxiLocation.mockList
  )
  
  TaxiRoomCreationView(viewModel: PreviewTaxiListViewModel(state: state))
}
#endif
