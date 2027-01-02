//
//  ReviewComposeView.swift
//  soap
//
//  Created by Soongyu Kwon on 02/10/2025.
//

import Foundation
import SwiftUI
import Factory
import BuddyDomain
import FirebaseAnalytics
import os

private let logger = Logger(subsystem: "org.sparcs.soap", category: "ReviewComposeView")

struct ReviewComposeView: View {
  let lectureID: Int
  let lectureName: String
  /// The review being edited; `nil` when writing a new one.
  let review: LectureReview?
  /// Called once the review has been saved.
  let onSave: () -> Void

  init(
    lectureID: Int,
    lectureName: String,
    editing review: LectureReview? = nil,
    onSave: @escaping () -> Void = {}
  ) {
    self.lectureID = lectureID
    self.lectureName = lectureName
    self.review = review
    self.onSave = onSave
    if let review {
      _grade = State(initialValue: Self.rating(from: review.grade))
      _load = State(initialValue: Self.rating(from: review.load))
      _speech = State(initialValue: Self.rating(from: review.speech))
      _content = State(initialValue: review.content)
    }
  }

  @Environment(\.dismiss) private var dismiss
  @Injected(\.v2ReviewUseCase) private var reviewUseCase: ReviewUseCaseProtocol?

  @State private var grade: Int = 5
  @State private var load: Int = 5
  @State private var speech: Int = 5
  @State private var content: String = ""

  @State private var isUploading: Bool = false
  @State private var showErrorAlert: Bool = false

  var body: some View {
    NavigationStack {
      ScrollView {
        TextField(
          "",
          text: $content,
          prompt: Text("Share your thoughts on \(lectureName)...", bundle: .module),
          axis: .vertical
        )
          .padding()
          .contentWidth()
      }
      .scrollDismissesKeyboard(.immediately)
      .navigationTitle(review == nil
        ? String(localized: "Write a Review", bundle: .module)
        : String(localized: "Edit Review", bundle: .module))
      .scrollEdgeEffectStyle(.soft, for: .top)
      .navigationBarTitleDisplayMode(.inline)
      .safeAreaBar(edge: .top) {
        HStack {
          Text("Grade", bundle: .module)
            .foregroundStyle(.tertiary)
            .fontWeight(.medium)
            .textCase(.uppercase)

          Picker(String(localized: "Grade", bundle: .module), selection: $grade) {
            Text("A").tag(5)
            Text("B").tag(4)
            Text("C").tag(3)
            Text("D").tag(2)
            Text("F").tag(1)
          }

          Text("Load", bundle: .module)
            .foregroundStyle(.tertiary)
            .fontWeight(.medium)
            .textCase(.uppercase)
          Picker(String(localized: "Load", bundle: .module), selection: $load) {
            Text("A").tag(5)
            Text("B").tag(4)
            Text("C").tag(3)
            Text("D").tag(2)
            Text("F").tag(1)
          }

          Text("Speech", bundle: .module)
            .foregroundStyle(.tertiary)
            .fontWeight(.medium)
            .textCase(.uppercase)
          Picker(String(localized: "Speech", bundle: .module), selection: $speech) {
            Text("A").tag(5)
            Text("B").tag(4)
            Text("C").tag(3)
            Text("D").tag(2)
            Text("F").tag(1)
          }
        }
        .font(.callout)
        .buttonStyle(.glass)
      }
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(String(localized: "Close", bundle: .module), systemImage: "xmark", role: .close) {
            dismiss()
          }
        }
        ToolbarItem(placement: .topBarTrailing) {
          Button(
            role: .confirm,
            action: {
              Task {
                guard let reviewUseCase else { return }
                isUploading = true
                defer { isUploading = false }
                do {
                  if let review {
                    try await reviewUseCase
                      .updateReview(
                        reviewID: review.id,
                        content: content,
                        grade: grade,
                        load: load,
                        speech: speech
                      )
                  } else {
                    try await reviewUseCase
                      .writeReview(
                        lectureID: lectureID,
                        content: content,
                        grade: grade,
                        load: load,
                        speech: speech
                      )
                  }
                  onSave()
                  dismiss()
                } catch {
                  logger.error("Failed to save review: \(error.localizedDescription, privacy: .public)")
                  showErrorAlert = true
                }
              }
            },
            label: {
              if isUploading {
                ProgressView()
              } else {
                Label(String(localized: "Done", bundle: .module), systemImage: "arrow.up")
              }
            }
          )
          .disabled(isUploading)
          .disabled(content.isEmpty)
        }
      }
      .alert(String(localized: "Error", bundle: .module), isPresented: $showErrorAlert, actions: {
        Button(String(localized: "Okay", bundle: .module), role: .close) { }
      }, message: {
        Text("There was an error. Please try again later.", bundle: .module)
      })
    }
    .analyticsScreen(name: "Review Compose", class: String(describing: Self.self))
  }

  /// The picker's value for a review's letter.
  private static func rating(from letter: String) -> Int {
    switch letter {
    case "B": 4
    case "C": 3
    case "D": 2
    case "F": 1
    default: 5
    }
  }
}

//#Preview {
//  ReviewComposeView(lecture: Lecture.mock, onWrite: { _ in
//
//  })
//}
