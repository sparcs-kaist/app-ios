//
//  TaxiDepartureHeader.swift
//  BuddyFeature
//

import SwiftUI
import BuddyDomain

/// When the ride leaves: the day and date on one line ("오늘 · 10월 26일 (월)"), the time large
/// beneath it, and a countdown beside the time once departure is under 12 hours away.
struct TaxiDepartureHeader: View {
  let date: Date

  @ScaledMetric(relativeTo: .largeTitle) private var timeSize: CGFloat = 64

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(date.taxiDepartureDayString)
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.secondary)

      HStack(spacing: 12) {
        Text(date.koreaTimeString)
          .font(.system(size: timeSize, weight: .semibold))
          .monospacedDigit()
          .lineLimit(1)
          .minimumScaleFactor(0.6)

        countdown
      }
    }
    .accessibilityElement(children: .combine)
  }

  @ViewBuilder
  private var countdown: some View {
		TimelineView(.periodic(from: .now, by: 1.0)) { context in
			let untilDeparture = date.timeIntervalSince(context.date)
			if untilDeparture > 0, untilDeparture < 12 * 60 * 60 {
				let tint: Color = untilDeparture < 60 * 60 ? .orange : .indigo
				// Not a `Label`: in a list row, as in the ride info, it shows only its icon.
				HStack(spacing: 4) {
					Image(systemName: "clock.fill")
					Text(
						Self.countdownFormatter.localizedString(
							for: date,
							relativeTo: context.date
						)
					)
					.contentTransition(.numericText(countsDown: true))
				}
				.font(.footnote.weight(.semibold))
				.foregroundStyle(tint)
				.padding(4)
				.padding(.trailing, 2)
				.background(tint.opacity(0.18), in: .capsule)
				.fixedSize()
				.animation(.spring, value: context.date)
			}
		}
  }
	
	private static let countdownFormatter: RelativeDateTimeFormatter = {
		let formatter = RelativeDateTimeFormatter()
		formatter.dateTimeStyle = .named
		formatter.unitsStyle = .abbreviated
		return formatter
	}()
}

extension Date {
  /// "Today · Mon, Oct 26" for today and tomorrow, otherwise just the date. Ends in "Korea Time"
  /// when the phone's own clock says something else.
  var taxiDepartureDayString: String {
    guard TimeZone.isAwayFromKorea else { return taxiDayString }
    return "\(taxiDayString) · \(String(localized: "Korea Time", bundle: .module))"
  }

  /// "Today · Mon, Oct 26" for today and tomorrow, otherwise just the date.
  var taxiDayString: String {
    let monthDay = formatted(.dateTime.month(.abbreviated).day().weekday(.abbreviated).inKorea)
    let relative = DateFormatter()
    relative.timeZone = .korea
    relative.dateStyle = .short
    relative.doesRelativeDateFormatting = true
    let plain = DateFormatter()
    plain.timeZone = .korea
    plain.dateStyle = .short
    let word = relative.string(from: self)
    return word == plain.string(from: self) ? monthDay : "\(word) · \(monthDay)"
  }
}

#Preview {
  VStack(alignment: .leading, spacing: 24) {
    TaxiDepartureHeader(date: .now.addingTimeInterval(25 * 60))
    TaxiDepartureHeader(date: .now.addingTimeInterval(5 * 60 * 60))
    TaxiDepartureHeader(date: .now.addingTimeInterval(3 * 24 * 60 * 60))
  }
  .padding()
}
