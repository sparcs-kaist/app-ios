import Foundation
import SwiftUI

struct TaxiSettlementAmountSheet: View {
  let participantCount: Int
  /// Whether your account goes out with the request, for the others to pay into.
  let hasBankAccount: Bool
  let onCommit: (Int) -> Void

  @Environment(\.dismiss) private var dismiss
  @FocusState private var isAmountFocused: Bool
  @State private var amountText: String = ""
  @State private var detent: PresentationDetent = .medium

  private var totalAmount: Int? {
    guard let amount = Int(amountText), amount > 0 else { return nil }
    return amount
  }

  private var perPersonAmount: Int? {
    guard let totalAmount, participantCount > 0 else { return nil }
    return totalAmount / participantCount
  }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          HStack {
            Text("₩")
              .foregroundStyle(.secondary)
            
            TextField(String(localized: "Enter amount", bundle: .module), text: $amountText)
              .keyboardType(.numberPad)
              .focused($isAmountFocused)
              .onChange(of: isAmountFocused) { wasFocused, isFocused in
                if wasFocused && !isFocused {
                  normalizeAmount()
                }
              }
          }

          HStack {
            Text("Participants", bundle: .module)
            Spacer()
            Text("\(participantCount) people", bundle: .module)
              .foregroundStyle(.secondary)
          }

          if let perPersonAmount {
            HStack {
              Text("Per person", bundle: .module)
              Spacer()
              Text(formattedWon(perPersonAmount))
                .fontWeight(.semibold)
            }
          }
        } header: {
          Text("Total amount", bundle: .module)
        } footer: {
          Text("The per-person amount is rounded down to whole won.", bundle: .module)
        }

        if !hasBankAccount {
          Section {
            Label {
              VStack(alignment: .leading, spacing: 4) {
                Text("No Bank Account", bundle: .module)
                  .font(.headline)
                Text("The others won't see where to send the money. Add your bank account in Settings, under Taxi, first.", bundle: .module)
                  .font(.subheadline)
                  .foregroundStyle(.secondary)
              }
            } icon: {
              Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            }
          }
        }
      }
      .navigationTitle(Text("Request Settlement", bundle: .module))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          // Title and symbol both: a vertical bar on iPhone Duo shows only
          // symbols, and shows a title-only item as a separate pill.
          Button(String(localized: "Cancel", bundle: .module), systemImage: "xmark", role: .cancel) {
            dismiss()
          }
        }

        ToolbarItem(placement: .confirmationAction) {
          Button(String(localized: "Request Settlement", bundle: .module), systemImage: "checkmark", role: .confirm) {
            guard let totalAmount else { return }
            onCommit(totalAmount)
            dismiss()
          }
          .disabled(totalAmount == nil || participantCount == 0)
        }
      }
    }
    // `.large` for short screens, where a medium sheet leaves little room
    // above the keyboard; the selection keeps medium as the opening height.
    .presentationDetents([.medium, .large], selection: $detent)
    .presentationDragIndicator(.visible)
  }

  private func formattedWon(_ amount: Int) -> String {
    "₩" + amount.formatted(.number.grouping(.automatic))
  }

  private func normalizeAmount() {
    let trimmedAmount = amountText.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let amount = Int(trimmedAmount), amount > 0 else {
      amountText = ""
      return
    }

    amountText = String(amount)
  }
}
