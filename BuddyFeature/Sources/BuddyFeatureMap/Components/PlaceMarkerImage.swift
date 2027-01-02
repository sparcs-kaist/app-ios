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
  static func disc(for category: CampusPlaceCategory, text: String? = nil, isDark: Bool, theme: CampusMapTheme? = nil) -> UIImage {
    let palette = theme?.palette(category) ?? category.palette
    if let theme, theme.markerShape == .bare {
      return bareSymbol(of: category, text: text, color: isDark ? palette.darkLabel : palette.marker, edge: theme.markerOutline)
    }
    if let theme, theme.markerShape == .drop {
      return smallDrop(for: category, text: text, theme: theme)
    }
    let size = CGSize(width: 26, height: 26)
    return UIGraphicsImageRenderer(size: size).image { renderer in
      let ring = CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2)
      let ringWidth: CGFloat = theme?.markerShape == .pin ? 1.75 : 1
      renderer.cgContext.setShadow(offset: CGSize(width: 0, height: 0.5), blur: 1.5, color: UIColor.black.withAlphaComponent(0.3).cgColor)
      (theme?.markerOutline ?? (isDark ? darkInk : .white)).setFill()
      outline(in: ring, shape: theme?.markerShape).fill()
      renderer.cgContext.setShadow(offset: .zero, blur: 0, color: nil)
      let color = theme?.markerFill ?? palette.marker
      fill(
        // A pin's tail belongs to its ring alone.
        outline(in: ring.insetBy(dx: ringWidth, dy: ringWidth), shape: theme?.markerShape == .pin ? .round : theme?.markerShape),
        from: theme == nil ? color.mix(with: .white, by: 0.22) : color,
        to: color,
        in: renderer.cgContext
      )
      let center = CGPoint(x: ring.midX, y: ring.midY)
      let ink = palette.icon ?? theme?.markerIcon ?? (isDark ? darkInk : .white)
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

  private static func smallDrop(for category: CampusPlaceCategory, text: String?, theme: CampusMapTheme) -> UIImage {
    UIGraphicsImageRenderer(size: CGSize(width: 26, height: 32)).image { renderer in
      let center = CGPoint(x: 13, y: 12)
      renderer.cgContext.setShadow(offset: CGSize(width: 0, height: 0.5), blur: 1.5, color: UIColor.black.withAlphaComponent(0.3).cgColor)
      theme.markerOutline.setFill()
      drop(center: center, radius: 10.75, length: 18.5).fill()
      renderer.cgContext.setShadow(offset: .zero, blur: 0, color: nil)
      (theme.markerFill ?? theme.palette(category).marker).setFill()
      drop(center: center, radius: 10, length: 16.5).fill()
      if let text {
        draw(text, pointSize: 9.5, color: theme.markerIcon, at: center, width: 15)
      } else if category.isPlainOnMap {
        theme.markerIcon.setFill()
        circle(at: center, radius: 3).fill()
      } else {
        drawGlyph(of: category, pointSize: 9, color: theme.markerIcon, at: center, fitting: CGSize(width: 13, height: 13))
      }
    }
  }

  private static func bareSymbol(of category: CampusPlaceCategory, text: String?, color: UIColor, edge: UIColor) -> UIImage {
    UIGraphicsImageRenderer(size: CGSize(width: 26, height: 26)).image { _ in
      @MainActor func draw(_ color: UIColor, at center: CGPoint) {
        if let text {
          self.draw(text, pointSize: 12, color: color, at: center, width: 22)
        } else if category.isPlainOnMap {
          color.setFill()
          circle(at: center, radius: 3).fill()
        } else {
          drawGlyph(of: category, pointSize: 13, color: color, at: center, fitting: CGSize(width: 18, height: 18))
        }
      }
      let center = CGPoint(x: 13, y: 13)
      for step in 0..<12 {
        let angle = CGFloat(step) * .pi / 6
        draw(edge, at: CGPoint(x: center.x + cos(angle) * 1.5, y: center.y + sin(angle) * 1.5))
      }
      draw(color, at: center)
    }
  }

  /// How far the place itself is above the bottom of the balloon's picture.
  static let balloonBottomMargin: CGFloat = 12

  /// The place in focus, to Apple Maps' measurements: a large disc in a thick border that runs
  /// down into a short tail, over a dot on the very spot.
  static func balloon(for category: CampusPlaceCategory, text: String? = nil, isDark: Bool, theme: CampusMapTheme? = nil) -> UIImage {
    balloon(color: (theme?.palette(category) ?? category.palette).marker, isDark: isDark, theme: theme) { pointSize, ink, center, limit in
      if let text {
        draw(text, pointSize: pointSize - (theme?.hasDropMarkers == true ? 1 : 2), color: ink, at: center, width: limit + 10)
      } else {
        drawGlyph(of: category, pointSize: pointSize, weight: .medium, color: ink, at: center, fitting: CGSize(width: limit, height: limit))
      }
    }
  }

  /// An end of a ride, in the same design, with a system symbol of its own.
  static func rideStop(symbol: String, color: UIColor, isDark: Bool, theme: CampusMapTheme?) -> UIImage {
    balloon(color: color, isDark: isDark, theme: theme) { pointSize, ink, center, _ in
      let configuration = UIImage.SymbolConfiguration(pointSize: pointSize * 0.85, weight: .semibold)
      guard let glyph = UIImage(systemName: symbol, withConfiguration: configuration)?
        .withTintColor(ink, renderingMode: .alwaysOriginal) else { return }
      glyph.draw(at: CGPoint(x: center.x - glyph.size.width / 2, y: center.y - glyph.size.height / 2))
    }
  }

  /// `drawFace` gets the size, colour and centre of what goes on the balloon, and the room there is for it.
  private static func balloon(
    color: UIColor, isDark: Bool, theme: CampusMapTheme?, drawFace: (CGFloat, UIColor, CGPoint, CGFloat) -> Void
  ) -> UIImage {
    if let theme, theme.hasDropMarkers {
      return largeDrop(color: color, theme: theme, drawFace: drawFace)
    }
    let size = CGSize(width: 92, height: 107)
    return UIGraphicsImageRenderer(size: size).image { renderer in
      let context = renderer.cgContext
      let spot = CGPoint(x: size.width / 2, y: size.height - balloonBottomMargin)
      let center = CGPoint(x: spot.x, y: spot.y - 49)
      let border = theme?.markerFill ?? theme?.markerOutline ?? (isDark ? UIColor(red: 0.14, green: 0.18, blue: 0.24, alpha: 1) : .white)
      let colors = if let theme {
        (theme.selectedFill ?? color, theme.selectedFill ?? color)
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
      drawFace(30, ink, center, 36)
    }
  }

  /// The place in focus as a drop, its point on the very spot.
  private static func largeDrop(color: UIColor, theme: CampusMapTheme, drawFace: (CGFloat, UIColor, CGPoint, CGFloat) -> Void) -> UIImage {
    let size = CGSize(width: 92, height: 107)
    return UIGraphicsImageRenderer(size: size).image { renderer in
      let context = renderer.cgContext
      let center = CGPoint(x: size.width / 2, y: size.height - balloonBottomMargin - 46)
      context.setShadow(offset: CGSize(width: 0, height: 2), blur: 6, color: UIColor.black.withAlphaComponent(0.35).cgColor)
      (theme.selectedFill ?? color).setFill()
      drop(center: center, radius: 28, length: 46).fill()
      context.setShadow(offset: .zero, blur: 0, color: nil)
      drawFace(26, theme.selectedIcon, center, 32)
    }
  }

  /// A circle drawn down to a point `length` below its centre.
  private static func drop(center: CGPoint, radius: CGFloat, length: CGFloat) -> UIBezierPath {
    let angle = CGFloat.pi * 0.17
    let path = UIBezierPath(arcCenter: center, radius: radius, startAngle: .pi - angle, endAngle: angle, clockwise: true)
    let tip = CGPoint(x: center.x, y: center.y + length)
    let side = CGPoint(x: cos(angle) * radius, y: sin(angle) * radius)
    // Leaves the circle along its edge and bends in to the point.
    let bend = CGPoint(x: side.x - sin(angle) * radius * 0.5, y: side.y + cos(angle) * radius * 0.5)
    path.addCurve(to: tip, controlPoint1: CGPoint(x: center.x + bend.x, y: center.y + bend.y), controlPoint2: CGPoint(x: tip.x + radius * 0.12, y: tip.y - radius * 0.3))
    path.addCurve(to: CGPoint(x: center.x - side.x, y: center.y + side.y), controlPoint1: CGPoint(x: tip.x - radius * 0.12, y: tip.y - radius * 0.3), controlPoint2: CGPoint(x: center.x - bend.x, y: center.y + bend.y))
    path.close()
    return path
  }

  private static func circle(at center: CGPoint, radius: CGFloat) -> UIBezierPath {
    UIBezierPath(arcCenter: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: true)
  }

  private static func outline(in rect: CGRect, shape: CampusMapTheme.MarkerShape?) -> UIBezierPath {
    if shape == .banner {
      let bar = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height * 0.16)
      let path = UIBezierPath(rect: bar)
      path.append(UIBezierPath(rect: rect.insetBy(dx: rect.width * 0.08, dy: 0)))
      return path
    }
    if shape == .pin {
      let path = UIBezierPath(ovalIn: rect)
      path.move(to: CGPoint(x: rect.midX - 4.5, y: rect.maxY - 1.5))
      path.addLine(to: CGPoint(x: rect.midX + 4.5, y: rect.maxY - 1.5))
      path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY + 2))
      path.close()
      return path
    }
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
  private static func balloonOutline(center: CGPoint, shape: CampusMapTheme.MarkerShape?) -> UIBezierPath {
    if shape == .cut {
      let path = outline(in: CGRect(x: center.x - 33, y: center.y - 33, width: 66, height: 66), shape: shape)
      path.move(to: CGPoint(x: center.x - 8, y: center.y + 32))
      path.addLine(to: CGPoint(x: center.x + 8, y: center.y + 32))
      path.addLine(to: CGPoint(x: center.x, y: center.y + 41))
      path.close()
      return path
    }
    if shape == .banner {
      let path = outline(in: CGRect(x: center.x - 33, y: center.y - 33, width: 66, height: 66), shape: shape)
      path.append(UIBezierPath(rect: CGRect(x: center.x - 2.5, y: center.y + 32, width: 5, height: 14)))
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
    guard let glyph = category.symbolImage(with: configuration)?
      .withTintColor(color, renderingMode: .alwaysOriginal) else { return }
    let scale = limit.map { min(1, $0.width / glyph.size.width, $0.height / glyph.size.height) } ?? 1
    let size = CGSize(width: glyph.size.width * scale, height: glyph.size.height * scale)
    glyph.draw(in: CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height))
  }
}

private extension CampusMapTheme {
  /// Whether the place in focus is a plain drop.
  var hasDropMarkers: Bool {
    markerShape == .pin || markerShape == .drop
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
