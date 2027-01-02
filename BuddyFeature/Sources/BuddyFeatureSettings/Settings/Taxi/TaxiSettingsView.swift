//
//  TaxiSettingsView.swift
//  soap
//
//  Created by 하정우 on 8/8/25.
//

import Foundation
import SwiftUI
import BuddyDomain
import BuddyFeatureShared
import FirebaseAnalytics

struct TaxiSettingsView: View {
  @State private var vm: TaxiSettingsViewModelProtocol
  @State private var safariURL: URL?
  @State private var showAlert: Bool = false

  @Environment(\.dismiss) var dismiss

  init(vm: TaxiSettingsViewModelProtocol = TaxiSettingsViewModel()) {
    _vm = State(initialValue: vm)
  }

  var body: some View {
    Group {
      switch vm.state {
      case .loading:
        loadingView
          .redacted(reason: .placeholder)
      case .loaded:
        loadedView
          .disabled(vm.isSaving)
      case .error(let message):
        ContentUnavailableView(String(localized: "Error", bundle: .module), systemImage: "wifi.exclamationmark", description: Text(message))
      }
    }
    .animation(.spring, value: showToggle)
    .task {
      await vm.fetchUser()
      if !hasNumberRegistered {
        vm.showBadge = true // showBadge defaults to true for users without a registered phone number
      }
    }
    .toolbar {
      ToolbarItem(placement: .confirmationAction) {
        if vm.isSaving {
          ProgressView()
        } else {
          Button(String(localized: "Done", bundle: .module), systemImage: "checkmark", role: .confirm) {
            if hasNumberChanged {
              showAlert = true
            } else {
              save()
            }
          }
          .disabled(!isValid)
        }
      }
    }
    .transition(.opacity.animation(.easeInOut(duration: 0.3)))
    .fullScreenCover(item: $safariURL) {
      SafariViewWrapper(url: $0)
    }
    .navigationTitle(String(localized: "Taxi", bundle: .module))
    .alert(String(localized: "Warning", bundle: .module), isPresented: $showAlert, actions: {
      Button(role: .cancel) { }

      Button(role: .confirm, action: {
        save()
      }, label: {
        Text("Confirm", bundle: .module)
      })
    }, message: {
      Text("Phone number can be set only once. Is the number you want to use correct?\n\n\(vm.phoneNumber.formatPhoneNumber())", bundle: .module)
    })
    .analyticsScreen(name: "Taxi Settings", class: String(describing: Self.self))
  }

  /// Closes the screen only once everything is saved; otherwise the alert says what wasn't.
  private func save() {
    Task {
      if await vm.editInformation() {
        dismiss()
      }
    }
  }

  @ViewBuilder
  var loadingView: some View {
    List {
      RowElementView(title: "Nickname", content: "Unknown")
      RowElementView(title: "Bank Account", content: "Unknown")
      RowElementView(title: "Phone Number", content: "Unknown")
      RowElementView(title: "Preferred Location", content: "Unknown")
    }
  }

  @ViewBuilder
  var loadedView: some View {
    List {
      Section {
        HStack {
          Text("Nickname", bundle: .module)
          Spacer()
          TextField(String(localized: "Enter Nickname", bundle: .module), text: $vm.nickname)
            .multilineTextAlignment(.trailing)
            .foregroundStyle(.secondary)
        }
        Picker(String(localized: "Bank Name", bundle: .module), selection: $vm.bankName) {
          Text("Select Bank", bundle: .module).tag(Optional<String>(nil))
          ForEach(Constants.taxiBankNameList, id: \.self) {
            Text($0).tag($0)
          }
        }
        HStack {
          Text("Bank Number", bundle: .module)
          Spacer()
          TextField(String(localized: "Enter Bank Number", bundle: .module), text: $vm.bankNumber)
            .multilineTextAlignment(.trailing)
            .foregroundStyle(.secondary)
            .keyboardType(.numberPad)
            .onChange(of: vm.bankNumber) {
              vm.bankNumber = vm.bankNumber.filter { $0.isASCIINumber }
            }
        }
        HStack {
          Text("Phone Number", bundle: .module)
          Spacer()
          TextField(String(localized: "Enter Phone Number", bundle: .module), text: $vm.phoneNumber)
            .keyboardType(.numberPad)
            .multilineTextAlignment(.trailing)
            .foregroundStyle(.secondary)
            .disabled(hasNumberRegistered)
            .onChange(of: vm.phoneNumber) {
              vm.phoneNumber = String(
                vm.phoneNumber
                  .prefix(Constants.phoneNumberLength)
                  .filter { $0.isASCIINumber }
              )
            }
        }
        if showToggle {
          HStack {
            Toggle(isOn: $vm.showBadge, label: {
              Text("Show Badge", bundle: .module)
            })
          }
          .transition(.slide)
        }
        HStack {
          Text("Preferred Location", bundle: .module)
          Spacer()
          TextField(String(localized: "Enter Preferred Location", bundle: .module), text: $vm.residence)
            .multilineTextAlignment(.trailing)
            .foregroundStyle(.secondary)
            .onChange(of: vm.residence) {
              vm.residence = String(vm.residence.prefix(Constants.taxiResidenceMaxLength))
            }
        }
      } header: {
        Text("Profile", bundle: .module)
      } footer: {
        Text("Tap a value to change it. Your phone number can't be changed once it's set.", bundle: .module)
      }

      Section(header: Text("Service", bundle: .module)) {
        navigationLinkWithIcon(destination: TaxiReportListView(), text: String(localized: "Report Details", bundle: .module), systemImage: "exclamationmark.bubble")
      }
    }
    .alert(String(localized: "Error", bundle: .module), isPresented: $vm.showAlert, actions: {
      Button(String(localized: "Okay", bundle: .module), role: .close) { }
    }, message: {
      Text(vm.alertContent)
    })
  }

  fileprivate func navigationLinkWithIcon(destination: some View, text: String, systemImage: String) -> some View {
    NavigationLink(destination: destination.navigationTitle(text).navigationBarTitleDisplayMode(.inline)) {
      HStack(alignment: .center) {
        Image(systemName: systemImage)
        Text(text)
      }
    }
  }

  private var isValid: Bool {
    guard let regex = Constants.taxiNicknameRegex else { return false }
    guard vm.state == .loaded else { return false }

    return (isBankAccountValid && isPhoneNumberValid)
    && isResidenceValid
    && (hasNumberChanged || hasBankAccountChanged || (hasNumberRegistered && hasBadgeChanged) || hasNicknameChanged || hasResidenceChanged)
    && (vm.nickname.wholeMatch(of: regex) != nil)
  }

  private var isBankAccountValid: Bool {
    (vm.bankName != nil && !vm.bankNumber.isEmpty) || (vm.bankName == nil && vm.bankNumber.isEmpty)
  }

  private var isPhoneNumberValid: Bool {
    vm.phoneNumber.isEmpty
    || (vm.phoneNumber.count == Constants.phoneNumberLength && vm.phoneNumber.allSatisfy { $0.isASCIINumber })
  }

  private var isResidenceValid: Bool {
    vm.residence.trimmingCharacters(in: .whitespacesAndNewlines).count <= Constants.taxiResidenceMaxLength
  }

  private var hasNumberRegistered: Bool {
    vm.user?.phoneNumber?.isEmpty == false
  }

  private var hasNumberChanged: Bool {
    vm.user?.phoneNumber?.isEmpty != false
    && !vm.phoneNumber.isEmpty
  }

  private var hasBadgeChanged: Bool {
    vm.user?.badge != vm.showBadge
  }

  private var hasNicknameChanged: Bool {
    vm.user?.nickname != vm.nickname
  }

  private var hasBankAccountChanged: Bool {
    guard let account = vm.user?.account, !account.isEmpty else {
      return (vm.bankName?.isEmpty == false) || !vm.bankNumber.isEmpty
    }

    let components = account.split(separator: " ")

    if let name = components.first, let number = components.last {
      return (String(name) != vm.bankName) || (String(number) != vm.bankNumber)
    }

    return (vm.bankName?.isEmpty == false) || !vm.bankNumber.isEmpty
  }

  private var hasResidenceChanged: Bool {
    let currentResidence = (vm.user?.residence ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let newResidence = vm.residence.trimmingCharacters(in: .whitespacesAndNewlines)

    return currentResidence != newResidence
  }

  private var showToggle: Bool {
    vm.phoneNumber.count == Constants.phoneNumberLength
    && vm.phoneNumber.allSatisfy { $0.isASCIINumber }
  }
}

//#Preview("Loading State") {
//  let vm = MockTaxiSettingsViewModel()
//  vm.state = .loading
//
//  return NavigationStack {
//    TaxiSettingsView(vm: vm)
//  }
//}
//
//#Preview("Loaded State") {
//  let vm = MockTaxiSettingsViewModel()
//  vm.state = .loaded
//  vm.bankName = String(vm.user!.account.split(separator: " ").first!)
//  vm.bankNumber = String(vm.user!.account.split(separator: " ").last!)
//
//  return NavigationStack {
//    TaxiSettingsView(vm: vm)
//  }
//}
//
//#Preview("Error State") {
//  let vm = MockTaxiSettingsViewModel()
//  vm.state = .error(message: "Network error")
//
//  return NavigationStack {
//    TaxiSettingsView(vm: vm)
//  }
//}
