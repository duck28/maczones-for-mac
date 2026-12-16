import CoreGraphics
import Foundation
import Testing
@testable import ZonesmithCore

@Suite("Zonesmith Core Geometry & Config Tests")
struct ZonesmithCoreTests {
    @Test("Cocoa <-> Quartz coordinate conversions round-trip accurately across primary and secondary monitors")
    func coordinateRoundTrip() {
        let primaryHeight: CGFloat = 1080

        // Window on primary screen (Menu bar 32pt at top, Dock 48pt at bottom)
        let primaryVisibleCocoa = CGRect(x: 0, y: 48, width: 1920, height: 1000)
        let primaryVisibleQuartz = ScreenCoordinates.cocoaRectToQuartz(primaryVisibleCocoa, primaryScreenHeight: primaryHeight)
        #expect(primaryVisibleQuartz == CGRect(x: 0, y: 32, width: 1920, height: 1000))
        #expect(ScreenCoordinates.quartzRectToCocoa(primaryVisibleQuartz, primaryScreenHeight: primaryHeight) == primaryVisibleCocoa)

        // Secondary display positioned above primary display (y = 1080 in Cocoa -> negative y in Quartz)
        let upperDisplayCocoa = CGRect(x: 0, y: 1080, width: 2560, height: 1440)
        let upperDisplayQuartz = ScreenCoordinates.cocoaRectToQuartz(upperDisplayCocoa, primaryScreenHeight: primaryHeight)
        #expect(upperDisplayQuartz == CGRect(x: 0, y: -1440, width: 2560, height: 1440))
        #expect(ScreenCoordinates.quartzRectToCocoa(upperDisplayQuartz, primaryScreenHeight: primaryHeight) == upperDisplayCocoa)

        // Point round-trip
        let point = CGPoint(x: 450, y: 200)
        let quartzPoint = ScreenCoordinates.cocoaPointToQuartz(point, primaryScreenHeight: primaryHeight)
        #expect(quartzPoint == CGPoint(x: 450, y: 880))
        #expect(ScreenCoordinates.quartzPointToCocoa(quartzPoint, primaryScreenHeight: primaryHeight) == point)
    }

    @Test("Zone spacing applies outer margin on screen edges and exact gap between adjacent zones")
    func zoneSpacingMath() {
        let visible = CGRect(x: 0, y: 25, width: 2000, height: 1000)
        let left = BuiltInLayouts.twoColumns.zones[0].rect
        let right = BuiltInLayouts.twoColumns.zones[1].rect

        let leftRect = ZoneGeometryEngine.zoneRectInQuartz(
            normalized: left,
            visibleFrameQuartz: visible,
            spacing: 12,
            outerMargin: 10
        )
        let rightRect = ZoneGeometryEngine.zoneRectInQuartz(
            normalized: right,
            visibleFrameQuartz: visible,
            spacing: 12,
            outerMargin: 10
        )

        // Left touches outer left (10pt) and inner right (6pt) -> x = 10, width = 984
        #expect(leftRect == CGRect(x: 10, y: 35, width: 984, height: 980))
        // Right touches inner left (6pt) and outer right (10pt) -> x = 1006, width = 984
        #expect(rightRect == CGRect(x: 1006, y: 35, width: 984, height: 980))
        // Exact gap between adjacent zones equals spacing (1006 - (10 + 984) == 12)
        #expect(rightRect.minX - leftRect.maxX == 12)
    }

    @Test("Multi-zone spanning computes union across grid quadrants")
    func multiZoneSpanning() {
        let layout = BuiltInLayouts.quadrants
        // Spanning Top-Left (0) to Bottom-Left (2) covers indices [0, 2]
        let leftHalf = ZoneGeometryEngine.spannedZoneIndices(from: 0, to: 2, in: layout)
        #expect(leftHalf == [0, 2])
        let leftUnion = ZoneGeometryEngine.combinedRect(for: leftHalf, in: layout)
        #expect(leftUnion == NormalizedRect(x: 0, y: 0, width: 0.5, height: 1.0))

        // Spanning Top-Left (0) to Bottom-Right (3) covers all 4 zones
        let fullSpan = ZoneGeometryEngine.spannedZoneIndices(from: 0, to: 3, in: layout)
        #expect(fullSpan == [0, 1, 2, 3])
        let fullUnion = ZoneGeometryEngine.combinedRect(for: fullSpan, in: layout)
        #expect(fullUnion == NormalizedRect(x: 0, y: 0, width: 1.0, height: 1.0))
    }

    @Test("Hit testing finds exact zone and smallest enclosing zone when overlapping")
    func hitTesting() {
        let layout = BuiltInLayouts.priorityGrid
        #expect(ZoneGeometryEngine.hitTestZone(at: CGPoint(x: 0.1, y: 0.5), in: layout) == 0)
        #expect(ZoneGeometryEngine.hitTestZone(at: CGPoint(x: 0.5, y: 0.5), in: layout) == 1)
        #expect(ZoneGeometryEngine.hitTestZone(at: CGPoint(x: 0.9, y: 0.5), in: layout) == 2)

        // Overlapping layout: smaller inner zone wins over larger background zone
        let overlapping = ZoneLayout(
            name: "Overlap",
            zones: [
                Zone(name: "Big", rect: NormalizedRect(x: 0.0, y: 0.0, width: 1.0, height: 1.0)),
                Zone(name: "Pip", rect: NormalizedRect(x: 0.6, y: 0.6, width: 0.3, height: 0.3))
            ]
        )
        #expect(ZoneGeometryEngine.hitTestZone(at: CGPoint(x: 0.7, y: 0.7), in: overlapping) == 1)
        #expect(ZoneGeometryEngine.hitTestZone(at: CGPoint(x: 0.2, y: 0.2), in: overlapping) == 0)
    }

    @Test("Matching zone index detects snapped window frame")
    func matchingZoneIndex() {
        let visible = CGRect(x: 0, y: 25, width: 1800, height: 900)
        let layout = BuiltInLayouts.threeColumns
        let zone2Frame = ZoneGeometryEngine.zoneRectInQuartz(
            normalized: layout.zones[1].rect,
            visibleFrameQuartz: visible,
            spacing: 8,
            outerMargin: 8
        )
        let detected = ZoneGeometryEngine.matchingZoneIndex(
            forWindowQuartzFrame: zone2Frame,
            in: layout,
            visibleFrameQuartz: visible,
            spacing: 8,
            outerMargin: 8
        )
        #expect(detected == 1)
    }

    @Test("Splitting zones divides vertically and horizontally without gaps")
    func zoneSplitting() {
        let base = NormalizedRect(x: 0.2, y: 0.1, width: 0.6, height: 0.8)
        let (left, right) = base.splitVertically()
        #expect(abs(left.width - 0.3) < 0.0001)
        #expect(abs(right.x - 0.5) < 0.0001)
        #expect(abs(right.maxX - 0.8) < 0.0001)

        let (top, bottom) = base.splitHorizontally()
        #expect(abs(top.height - 0.4) < 0.0001)
        #expect(abs(bottom.y - 0.5) < 0.0001)
        #expect(abs(bottom.maxY - 0.9) < 0.0001)
    }

    @Test("ConfigStore persists and reloads custom layouts and monitor assignments")
    func configStorePersistence() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ZonesmithTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let configURL = tempDir.appendingPathComponent("config.json")
        let store = ConfigStore(fileURL: configURL)

        var config = AppConfiguration()
        let custom = ZoneLayout(
            name: "Ultrawide Dev",
            zones: [
                Zone(name: "Editor", rect: NormalizedRect(x: 0.0, y: 0.0, width: 0.7, height: 1.0)),
                Zone(name: "Terminal", rect: NormalizedRect(x: 0.7, y: 0.0, width: 0.3, height: 1.0))
            ]
        )
        config.layouts.append(custom)
        config.displayAssignments["DISPLAY-1"] = custom.id
        config.zoneSpacing = 14
        config.dragActivationModifier = .option
        config.showMenuBarIcon = false
        config.edgeSnapEnabled = false
        config.arrowKeyMode = .cycleZones

        try store.save(config)
        let reloaded = store.load()

        #expect(reloaded == config)
        #expect(reloaded.layout(for: "DISPLAY-1").id == custom.id)
        #expect(reloaded.showMenuBarIcon == false)
        #expect(reloaded.edgeSnapEnabled == false)
        #expect(reloaded.arrowKeyMode == .cycleZones)
    }

    @Test("Config from the MacZones folder is copied once and never overwrites an existing Zonesmith config")
    func legacyConfigMigration() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let legacy = root.appendingPathComponent("MacZones/config.json")
        let current = root.appendingPathComponent("Zonesmith/config.json")
        try FileManager.default.createDirectory(at: legacy.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("legacy".utf8).write(to: legacy)

        ConfigStore.migrateLegacyConfig(from: legacy, to: current)
        #expect(try String(contentsOf: current, encoding: .utf8) == "legacy")
        #expect(FileManager.default.fileExists(atPath: legacy.path))

        try Data("current".utf8).write(to: current)
        ConfigStore.migrateLegacyConfig(from: legacy, to: current)
        #expect(try String(contentsOf: current, encoding: .utf8) == "current")
    }

    @Test("Legacy config JSON decodes cleanly with sensible defaults for new fields")
    func legacyConfigBackwardsCompatibility() throws {
        let legacyJSON = """
        {
          "defaultLayoutID": "11111111-1111-1111-1111-111111111101",
          "displayAssignments": {},
          "dragActivationModifier": "shift",
          "dragSnapEnabled": true,
          "hotkeysEnabled": true,
          "layouts": [],
          "multiZoneModifier": "option",
          "outerMargin": 8,
          "overlayOpacity": 0.32,
          "showZoneNumbers": true,
          "zoneSpacing": 8
        }
        """
        let decoded = try JSONDecoder().decode(AppConfiguration.self, from: Data(legacyJSON.utf8))
        #expect(decoded.showMenuBarIcon == true)
        #expect(decoded.edgeSnapEnabled == true)
        #expect(decoded.arrowKeyMode == .standardHalves)
        #expect(decoded.checkForUpdatesAutomatically == true)
        #expect(decoded.hasCompletedOnboarding == false)
        #expect(decoded.overlayStyle == .systemGlass)
        #expect(decoded.overlayAccent == .system)
        #expect(decoded.overlayCornerRadius == 14.0)
        #expect(decoded.showZoneLabels == true)
        #expect(decoded.animateOverlays == true)
    }

    @Test("SemanticVersion parses tags and compares versions accurately")
    func semanticVersionComparison() {
        let v100 = SemanticVersion(parsing: "v1.0.0")
        let v110 = SemanticVersion(parsing: "1.1.0")
        let v1100 = SemanticVersion(parsing: "v1.10.0")
        let v200 = SemanticVersion(parsing: "v2.0.0-beta.1")

        #expect(v100 == SemanticVersion(major: 1, minor: 0, patch: 0))
        #expect(v100! < v110!)
        #expect(v110! < v1100!)
        #expect(v1100! < v200!)
        #expect(SemanticVersion(parsing: "not-a-version") == nil)
    }

    @Test("EdgeSnapDetector identifies corners, edges, bottom thirds, and ignores screen center")
    func edgeSnapDetection() {
        let visible = CGRect(x: 0, y: 25, width: 1920, height: 1000)

        // Screen interior produces no edge snap
        #expect(EdgeSnapDetector.detect(quartzPoint: CGPoint(x: 960, y: 525), in: visible) == nil)

        // Left, right, top edges
        #expect(EdgeSnapDetector.detect(quartzPoint: CGPoint(x: 4, y: 500), in: visible) == .leftHalf)
        #expect(EdgeSnapDetector.detect(quartzPoint: CGPoint(x: 1916, y: 500), in: visible) == .rightHalf)
        #expect(EdgeSnapDetector.detect(quartzPoint: CGPoint(x: 960, y: 28), in: visible) == .maximize)

        // Four corners
        #expect(EdgeSnapDetector.detect(quartzPoint: CGPoint(x: 5, y: 30), in: visible) == .topLeftQuarter)
        #expect(EdgeSnapDetector.detect(quartzPoint: CGPoint(x: 1915, y: 30), in: visible) == .topRightQuarter)
        #expect(EdgeSnapDetector.detect(quartzPoint: CGPoint(x: 5, y: 1020), in: visible) == .bottomLeftQuarter)
        #expect(EdgeSnapDetector.detect(quartzPoint: CGPoint(x: 1915, y: 1020), in: visible) == .bottomRightQuarter)

        // Bottom edge thirds (outside corner band)
        #expect(EdgeSnapDetector.detect(quartzPoint: CGPoint(x: 350, y: 1022), in: visible) == .leftThird)
        #expect(EdgeSnapDetector.detect(quartzPoint: CGPoint(x: 960, y: 1022), in: visible) == .centerThird)
        #expect(EdgeSnapDetector.detect(quartzPoint: CGPoint(x: 1550, y: 1022), in: visible) == .rightThird)

        // Dragging into a 75pt Dock at bottom or 38pt Menu Bar at top still triggers edge/corner snaps
        let fullFrame = CGRect(x: 0, y: 0, width: 1920, height: 1100)
        let visibleWithDock = CGRect(x: 0, y: 38, width: 1920, height: 987)
        #expect(EdgeSnapDetector.detect(quartzPoint: CGPoint(x: 960, y: 1095), in: visibleWithDock, fullFrameQuartz: fullFrame) == .centerThird)
        #expect(EdgeSnapDetector.detect(quartzPoint: CGPoint(x: 10, y: 1095), in: visibleWithDock, fullFrameQuartz: fullFrame) == .bottomLeftQuarter)
        #expect(EdgeSnapDetector.detect(quartzPoint: CGPoint(x: 960, y: 4), in: visibleWithDock, fullFrameQuartz: fullFrame) == .maximize)
    }

    @Test("StandardSnapAction normalized rects stay within unit bounds")
    func standardSnapBounds() {
        for action in StandardSnapAction.allCases {
            let r = action.normalizedRect
            #expect(r.minX >= 0.0 && r.maxX <= 1.0001)
            #expect(r.minY >= 0.0 && r.maxY <= 1.0001)
            #expect(r.width > 0.0 && r.height > 0.0)
        }
    }
}
