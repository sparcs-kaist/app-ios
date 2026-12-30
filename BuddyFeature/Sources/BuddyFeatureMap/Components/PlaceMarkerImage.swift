//
//  PlaceMarkerImage.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import SwiftUI
import UIKit
import BuddyDomain

/// The pictures MapLibre stamps on the map for places: the category's glyph on its colour, or a
/// shuttle stop's number, as a small disc, or as a balloon for the place in focus.
@MainActor
enum PlaceMarkerImage {
  static func name(for category: CampusPlaceCategory, text: String? = nil, isSelected: Bool = false) -> String {
    "place-\(category.rawValue)\(text.map { "-\($0)" } ?? "")\(isSelected ? "-selected" : "")"
  }

  /// White on colour inside a hairline ring; on a dark map the glyph and the ring are dark.
  static func disc(for category: CampusPlaceCategory, text: String? = nil, isDark: Bool, theme: CampusMapGameTheme? = nil) -> UIImage {
    let size = CGSize(width: 26, height: 26)
    return UIGraphicsImageRenderer(size: size).image { renderer in
      let ring = CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2)
      renderer.cgContext.setShadow(offset: CGSize(width: 0, height: 0.5), blur: 1.5, color: UIColor.black.withAlphaComponent(0.3).cgColor)
      (theme?.markerOutline ?? (isDark ? darkInk : .white)).setFill()
      outline(in: ring, shape: theme?.markerShape).fill()
      renderer.cgContext.setShadow(offset: .zero, blur: 0, color: nil)
      let color = theme?.markerFill ?? category.palette.marker
      fill(
        outline(in: ring.insetBy(dx: 1, dy: 1), shape: theme?.markerShape),
        from: theme?.markerFill ?? color.mix(with: .white, by: 0.22),
        to: color,
        in: renderer.cgContext
      )
      let center = CGPoint(x: ring.midX, y: ring.midY)
      let ink = theme?.markerIcon ?? (isDark ? darkInk : .white)
      if let text {
        draw(text, pointSize: 10, color: ink, at: center, width: 16)
      } else if category.isPlainOnMap {
        ink.setFill()
        UIBezierPath(ovalIn: CGRect(x: center.x - 3, y: center.y - 3, width: 6, height: 6)).fill()
      } else {
        drawGlyph(of: category, pointSize: 9.5, color: ink, at: center)
      }
    }
  }

  /// How far the place itself is above the bottom of the balloon's picture.
  static let balloonBottomMargin: CGFloat = 12

  /// The place in focus, to Apple Maps' measurements: a large disc in a thick border that runs
  /// down into a short tail, over a dot on the very spot.
  static func balloon(for category: CampusPlaceCategory, text: String? = nil, isDark: Bool, theme: CampusMapGameTheme? = nil) -> UIImage {
    let size = CGSize(width: 92, height: 107)
    return UIGraphicsImageRenderer(size: size).image { renderer in
      let context = renderer.cgContext
      let spot = CGPoint(x: size.width / 2, y: size.height - balloonBottomMargin)
      let center = CGPoint(x: spot.x, y: spot.y - 49)
      let border = theme?.markerFill ?? (isDark ? UIColor(red: 0.14, green: 0.18, blue: 0.24, alpha: 1) : .white)
      let color = category.palette.marker
      let colors = if let theme {
        (theme.selectedFill, theme.selectedFill)
      } else if isDark {
        (color.scaled(saturation: 0.68, brightness: 0.96, warmth: 0.012), color.scaled(saturation: 0.96, brightness: 0.84, warmth: -0.016))
      } else {
        (color.scaled(saturation: 0.84, brightness: 1.06, warmth: 0.022), color.scaled(saturation: 1.1, brightness: 1.01, warmth: -0.006))
      }

      border.setFill()
      context.setShadow(offset: CGSize(width: 0, height: 2), blur: 8, color: UIColor.black.withAlphaComponent(0.28).cgColor)
      balloonOutline(center: center, shape: theme?.markerShape).fill()
      context.setShadow(offset: .zero, blur: 2, color: UIColor.black.withAlphaComponent(0.2).cgColor)
      circle(at: spot, radius: 5).fill()
      context.setShadow(offset: .zero, blur: 0, color: nil)

      let face = CGRect(x: center.x - 30, y: center.y - 30, width: 60, height: 60)
      fill(outline(in: face, shape: theme?.markerShape), from: colors.0, to: colors.1, in: context)
      colors.1.setFill()
      circle(at: spot, radius: 3).fill()
      let ink = theme?.selectedIcon ?? (isDark ? color.scaled(saturation: 0.75, brightness: 0.22) : .white)
      if let text {
        draw(text, pointSize: 28, color: ink, at: center, width: 46)
      } else {
        drawGlyph(of: category, pointSize: 30, weight: .medium, color: ink, at: center, fitting: CGSize(width: 36, height: 36))
      }
    }
  }

  private static func circle(at center: CGPoint, radius: CGFloat) -> UIBezierPath {
    UIBezierPath(arcCenter: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: true)
  }

  private static func outline(in rect: CGRect, shape: CampusMapGameTheme.MarkerShape?) -> UIBezierPath {
    guard shape == .cut else { return UIBezierPath(ovalIn: rect) }
    let cut = rect.width * 0.26
    let path = UIBezierPath()
    path.move(to: CGPoint(x: rect.minX, y: rect.minY))
    path.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.minY))
    path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + cut))
    path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
    path.addLine(to: CGPoint(x: rect.minX + cut, y: rect.maxY))
    path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - cut))
    path.close()
    return path
  }

  /// The border's outer edge: a circle that curves into its tail instead of meeting it at a corner.
  private static func balloonOutline(center: CGPoint, shape: CampusMapGameTheme.MarkerShape?) -> UIBezierPath {
    if shape == .cut {
      let path = outline(in: CGRect(x: center.x - 33, y: center.y - 33, width: 66, height: 66), shape: shape)
      path.move(to: CGPoint(x: center.x - 8, y: center.y + 32))
      path.addLine(to: CGPoint(x: center.x + 8, y: center.y + 32))
      path.addLine(to: CGPoint(x: center.x, y: center.y + 41))
      path.close()
      return path
    }
    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
      CGPoint(x: center.x + x, y: center.y + y)
    }
    let angle = atan2(31.6, 12.5)
    let path = UIBezierPath(arcCenter: center, radius: 34, startAngle: .pi - angle, endAngle: angle, clockwise: true)
    path.addCurve(to: point(1.2, 40.5), controlPoint1: point(6.8, 33.8), controlPoint2: point(3.1, 37.2))
    path.addQuadCurve(to: point(-1.2, 40.5), controlPoint: point(0, 42))
    path.addCurve(to: point(-12.5, 31.6), controlPoint1: point(-3.1, 37.2), controlPoint2: point(-6.8, 33.8))
    path.close()
    return path
  }

  private static let darkInk = UIColor(red: 0.11, green: 0.13, blue: 0.17, alpha: 1)

  /// Lit from above, as Apple Maps' markers are.
  private static func fill(_ path: UIBezierPath, from top: UIColor, to bottom: UIColor, in context: CGContext) {
    let colors = [top.cgColor, bottom.cgColor] as CFArray
    guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) else { return }
    context.saveGState()
    path.addClip()
    context.drawLinearGradient(
      gradient,
      start: CGPoint(x: path.bounds.midX, y: path.bounds.minY),
      end: CGPoint(x: path.bounds.midX, y: path.bounds.maxY),
      options: []
    )
    context.restoreGState()
  }

  /// Shrunk to fit `width`, so "O11" keeps clear of the edge.
  private static func draw(_ text: String, pointSize: CGFloat, color: UIColor, at center: CGPoint, width: CGFloat) {
    func string(_ pointSize: CGFloat) -> NSAttributedString {
      let system = UIFont.systemFont(ofSize: pointSize, weight: .bold)
      let font = system.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: pointSize) } ?? system
      return NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
    }
    let full = string(pointSize)
    let fitted = string(pointSize * min(1, width / full.size().width))
    let size = fitted.size()
    fitted.draw(at: CGPoint(x: center.x - size.width / 2, y: center.y - size.height / 2))
  }

  /// Shrunk to fit `limit` where a wide symbol would crowd its disc.
  private static func drawGlyph(
    of category: CampusPlaceCategory,
    pointSize: CGFloat,
    weight: UIImage.SymbolWeight = .semibold,
    color: UIColor,
    at center: CGPoint,
    fitting limit: CGSize? = nil
  ) {
    let configuration = UIImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
    guard let glyph = UIImage(systemName: category.symbolName, withConfiguration: configuration)?
      .withTintColor(color, renderingMode: .alwaysOriginal) else { return }
    let scale = limit.map { min(1, $0.width / glyph.size.width, $0.height / glyph.size.height) } ?? 1
    let size = CGSize(width: glyph.size.width * scale, height: glyph.size.height * scale)
    glyph.draw(in: CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height))
  }
}

private extension CampusPlaceCategory {
  /// Kinds without a glyph worth telling apart, which get a dot, as Apple Maps gives buildings.
  var isPlainOnMap: Bool {
    self == .building || self == .other
  }
}

private extension UIColor {
  func mix(with other: UIColor, by fraction: Double) -> UIColor {
    UIColor(Color(self).mix(with: Color(other), by: fraction))
  }

  /// `warmth` turns oranges and browns towards yellow, or towards red when negative.
  func scaled(saturation saturationScale: CGFloat, brightness brightnessScale: CGFloat, warmth: CGFloat = 0) -> UIColor {
    var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0
    getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: nil)
    return UIColor(
      hue: (0.03..<0.17).contains(hue) ? hue + warmth : hue,
      saturation: min(saturation * saturationScale, 1),
      brightness: min(brightness * brightnessScale, 1),
      alpha: 1
    )
  }
}
