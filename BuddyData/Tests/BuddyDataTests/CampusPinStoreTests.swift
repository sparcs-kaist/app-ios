import Foundation
import Testing
import BuddyDomain

@Suite("Campus map pins")
struct CampusPinStoreTests {
  private func makeDefaults() -> UserDefaults {
    let name = "CampusPinStoreTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
  }

  @Test func startsWithNoPins() {
    #expect(CampusPinStore(defaults: makeDefaults()).pinnedPlaceIDs().isEmpty)
  }

  @Test func keepsPinsInOrderAcrossInstances() {
    let defaults = makeDefaults()
    CampusPinStore(defaults: defaults).save(["OV3", "N11", "0193a0a0-0000-7000-8000-000000000002"])
    #expect(CampusPinStore(defaults: defaults).pinnedPlaceIDs() == ["OV3", "N11", "0193a0a0-0000-7000-8000-000000000002"])
    CampusPinStore(defaults: defaults).save([])
    #expect(CampusPinStore(defaults: defaults).pinnedPlaceIDs().isEmpty)
  }
}
