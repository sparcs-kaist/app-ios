//
//  CompactTimetableSelector.swift
//  soap
//
//  Created by Soongyu Kwon on 05/01/2025.
//

import Foundation
import SwiftUI
import Haptica
import TipKit
import BuddyDomain

/// Whether the selector is showing its rename alert or delete confirmation.
struct TimetableSelectorDialogKey: PreferenceKey {
  static let defaultValue = false
  static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

struct CompactTimetableSelector: View {
  let semesters: [Semester]
  @Binding var selectedSemester: Semester?
  let timetables: [TimetableSummary]
  @Binding var selectedTimetableID: Int?
  let createTimetable: () async -> Void
  /// Copies the timetable on screen into a new one.
  let duplicateTimetable: () async -> Void
  let isDuplicating: Bool
  let renameTimetable: (String) async -> Void
  let deleteTimetable: () async -> Void
  let shareTimetable: () -> Void
  let canShareTimetable: Bool
	let isWide: Bool
  var isReadOnly: Bool = false
  /// Points at the table menu, which holds Share.
  var shareTip: ShareTimetableTip? = nil

  @State private var showRenameAlert: Bool = false
  @State private var renameText: String = ""
  @State private var showDeleteConfirmation: Bool = false

  var body: some View {
    ZStack {
      HStack {
				if isWide {
					Spacer()
				}
				
        semesterSelector
				
				if !isWide {
					Spacer()
				}

        tableSelector
					.confirmationDialog(
						String(localized: "Delete \"\(displayName)\"?", bundle: .module),
						isPresented: $showDeleteConfirmation,
						titleVisibility: .visible,
						actions: {
							Button(String(localized: "Delete", bundle: .module), role: .destructive, action: {
								Task {
									await deleteTimetable()
								}
							})
							
							Button(String(localized: "Cancel", bundle: .module), role: .cancel, action: {})
						},
						message: {
							Text("This timetable and its courses will be permanently deleted.", bundle: .module)
						}
					)
      }
    }
    .frame(height: 30)
    .preference(key: TimetableSelectorDialogKey.self, value: showRenameAlert || showDeleteConfirmation)
    .alert(String(localized: "Rename \"\(displayName)\"", bundle: .module), isPresented: $showRenameAlert, actions: {
      TextField(displayName, text: $renameText)

      Button(String(localized: "Confirm", bundle: .module), role: .confirm, action: {
        Task {
          await renameTimetable(renameText)
          renameText = ""
        }
      })
      .disabled(renameText.isEmpty || isReadOnly)

      Button(String(localized: "Cancel", bundle: .module), role: .cancel, action: {})
    }, message: {
      Text("Enter a new name for this timetable.", bundle: .module)
    })
  }

  var tableSelector: some View {
    Menu(content: {
      Button(action: {
        selectedTimetableID = nil
      }, label: {
        HStack {
          if selectedTimetableID == nil {
            Image(systemName: "checkmark")
          }
          Text("Academic Timetable", bundle: .module)
        }
      })

      ForEach(timetables) { timetable in
        Button(action: {
          selectedTimetableID = timetable.id
        }, label: {
          HStack {
            if selectedTimetableID == timetable.id {
              Image(systemName: "checkmark")
						}
            Text(timetable.title.isEmpty ? String(localized: "Untitled", bundle: .module) : timetable.title)
          }
        })
      }

      Button(String(localized: "New Table", bundle: .module), systemImage: "plus") {
        Task {
          await createTimetable()
        }
      }
      .disabled(isReadOnly)

      Divider()
			
			Button(String(localized: "Share", bundle: .module), systemImage: "square.and.arrow.up") {
        shareTimetable()
			}
      .disabled(!canShareTimetable)

      Button(String(localized: "Duplicate", bundle: .module), systemImage: "plus.square.on.square") {
        Task {
          await duplicateTimetable()
        }
      }
      .disabled(isDuplicating || isReadOnly)

      Button(String(localized: "Rename", bundle: .module), systemImage: "square.and.pencil") {
        showRenameAlert = true
      }
      .disabled(selectedTimetableID == nil || isReadOnly)

      Button(String(localized: "Delete", bundle: .module), systemImage: "trash", role: .destructive) {
        showDeleteConfirmation = true
      }
      .tint(nil)
      .disabled(selectedTimetableID == nil || isReadOnly)
    }, label: {
      HStack(spacing: 16) {
        Text(displayName)
          .fontWeight(.semibold)
          .contentTransition(.numericText())

        Image(systemName: "ellipsis")
      }
      .padding(12)
      .padding(.horizontal, 4)
      .contentShape(.rect)
    })
    .tint(.primary)
    .glassEffect(.regular.interactive())
    .popoverTip(shareTip)
  }

  private var semesterSelector: some View {
    HStack {
      Button(action: {
        Haptic.decrease.generate()
        selectPreviousSemester()
      }, label: {
        Image(systemName: "chevron.left")
      })
      .tint(.primary)
      .disabled(semesters.first == selectedSemester)
      .unredacted()

      Spacer()

      Text(selectedSemester?.description ?? String(localized: "Unknown", bundle: .module))
        .contentTransition(.numericText())
        .animation(.spring, value: selectedSemester?.id)

      Spacer()

      Button(action: {
        Haptic.increase.generate()
        selectNextSemester()
      }, label: {
        Image(systemName: "chevron.right")
      })
      .tint(.primary)
      .disabled(semesters.last == selectedSemester)
      .unredacted()
    }
    .frame(maxWidth: 160)
    .fontWeight(.semibold)
    .padding(12)
    .padding(.horizontal, 4)
    .glassEffect(.regular.interactive())
  }

  private func selectPreviousSemester() {
    guard
      let selectedSemester,
      let currentIndex = semesters.firstIndex(of: selectedSemester),
      currentIndex > 0
    else { return }

    withAnimation(.spring) {
      self.selectedSemester = semesters[currentIndex - 1]
    }
  }

  private func selectNextSemester() {
    guard
      let selectedSemester,
      let currentIndex = semesters.firstIndex(of: selectedSemester),
      currentIndex < semesters.count - 1
    else { return }

    withAnimation(.spring) {
      self.selectedSemester = semesters[currentIndex + 1]
    }
  }

  private var displayName: String {
    guard let timetable = selectedTimetable else {
      if let id = selectedTimetableID {
        return String(localized: "Timetable \(id)", bundle: .module)
      }
      return String(localized: "Academic Timetable", bundle: .module)
    }
    return timetable.title.isEmpty ? String(localized: "Untitled", bundle: .module) : timetable.title
  }

  private var selectedTimetable: TimetableSummary? {
    timetables.first(where: { $0.id == selectedTimetableID })
  }
}

#Preview {
//  CompactTimetableSelector()
//    .environment(TimetableViewModel())
//    .background(
//      Color(UIColor.systemGroupedBackground)
//    )
}
