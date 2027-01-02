//
//  TaxiReportView.swift
//  soap
//
//  Created by 김민찬 on 8/11/25.
//

import Foundation
import SwiftUI
import NukeUI
import Factory
import BuddyDomain
import FirebaseAnalytics
import os

private let logger = Logger(subsystem: "org.sparcs.soap", category: "TaxiReportView")

struct TaxiReportView: View {
  var room: TaxiRoom
  
  @State private var viewModel = TaxiReportViewModel()
  @State private var taxiUser: TaxiUser? = nil
  @State private var isUploading: Bool = false
  @Environment(\.dismiss) private var dismiss
  
  @State private var presentAlert: Bool = false
  @State private var alertTitle: String = ""
  @State private var alertContent: String = ""
  
  // MARK: - Dependencies
  @Injected(\.userUseCase) private var userUseCase: UserUseCaseProtocol?

  /// Participants other than the current user — the candidates that can be
  /// reported. Computed here rather than filtered inline in `ForEach`.
  private var otherParticipants: [TaxiParticipant] {
    room.participants.filter { $0.id != taxiUser?.oid }
  }

  var body: some View {
    NavigationStack {
      Form {
        Section(String(localized: "User to Report", bundle: .module)) {
          Picker(String(localized: "Select", bundle: .module), selection: $viewModel.selectedUser) {
            ForEach(otherParticipants) { part in
              TaxiReportUser(user: part).tag(part)
            }
          }
          .pickerStyle(.inline)
          .labelsHidden()
        }
        .task {
          guard let userUseCase else { return }
          
          self.taxiUser = await userUseCase.taxiUser
        }
        
        Section {
          Picker(String(localized: "Reason", bundle: .module), selection: $viewModel.selectedReason) {
            Text("Select", bundle: .module)
              .tag(TaxiReport.Reason?.none)
              .selectionDisabled()
            Text("Didn't Send Payment", bundle: .module)
              .tag(TaxiReport.Reason.noSettlement)
              .selectionDisabled(!room.isDeparted)
            Text("Didn't Show Up", bundle: .module)
              .tag(TaxiReport.Reason.noShow)
              .selectionDisabled(!room.isDeparted)
            Text("Other", bundle: .module).tag(TaxiReport.Reason.etcReason)
          }
          
          if viewModel.selectedReason == .etcReason {
            HStack {
              TextField(String(localized: "Details", bundle: .module), text: $viewModel.etcDetails)
              Text("\(viewModel.etcDetails.count)/\(viewModel.maxEtcDetailsLength)")
                .foregroundStyle(viewModel.etcDetails.count > viewModel.maxEtcDetailsLength ? .orange : .secondary)
            }
          }
        } header: {
          Text("Reason for Report", bundle: .module)
        } footer: {
          VStack(alignment: .leading, spacing: 8) {
            if !room.isDeparted {
              Text("You can report a missing payment or a no-show only after the departure time.", bundle: .module)
            }
            if viewModel.selectedReason == .noSettlement {
              Text("They'll get an email with the group's details, asking them to send you the money.", bundle: .module)
            }
          }
        }
      }
      .navigationTitle(String(localized: "Report", bundle: .module))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(String(localized: "Cancel", bundle: .module), systemImage: "xmark", role: .cancel) {
            dismiss()
          }
        }

        ToolbarItem(placement: .confirmationAction) {
          Button(
            role: .confirm,
            action: {
              isUploading = true
              Task {
                do {
                  defer { isUploading = false }
                  try await viewModel.createReport(roomID: room.id)
                  dismiss()
                } catch {
                  logger.error("Failed to create report: \(error.localizedDescription, privacy: .public)")
                  viewModel.handleException(error)
                  showAlert(title: String(localized: "Unable to Send Report", bundle: .module), content: error.localizedDescription)
                }
              }
            }, label: {
              if isUploading {
                ProgressView()
                  .tint(.white)
              } else {
                Label(String(localized: "Done", bundle: .module), systemImage: "arrow.up")
              }
            }
          )
          .disabled(!isValid || isUploading)
        }
      }
    }
    .alert(alertTitle, isPresented: $presentAlert, actions: {
      Button(String(localized: "Okay", bundle: .module), role: .close) { }
    }, message: {
      Text(alertContent)
    })
    .analyticsScreen(name: "Taxi Report", class: String(describing: Self.self))
  }
  
  var isValid: Bool {
    return (
      viewModel.selectedUser != nil && viewModel.selectedReason != nil &&
      (viewModel.selectedReason != .etcReason || (1...viewModel.maxEtcDetailsLength).contains(viewModel.etcDetails.count))
    )
  }
  
  private func showAlert(title: String, content: String) {
    alertTitle = title
    alertContent = content
    presentAlert = true
  }
}

#Preview {
  TaxiReportView(room: TaxiRoom.mock)
}
