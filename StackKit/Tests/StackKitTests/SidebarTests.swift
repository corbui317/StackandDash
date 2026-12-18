import Foundation
import Testing
@testable import StackKit

struct SidebarTests {
    @Test func nothingShowsWithNoServices() {
        #expect(SidebarLayout().visible(kinds: [], hasServers: false) == [])
    }

    @Test func pagesAppearWhenTheirAppIsAdded() {
        let layout = SidebarLayout()
        #expect(layout.visible(kinds: [.radarr], hasServers: false) == [.downloads, .calendar, .libraryHealth])
        #expect(layout.visible(kinds: [.docker, .plex], hasServers: true) == [.servers, .containers, .streams])
    }

    @Test func aPageRemovedByHandStaysRemoved() {
        var layout = SidebarLayout()
        layout.remove(.streams)
        #expect(layout.visible(kinds: [.plex], hasServers: false) == [])
        #expect(layout.hidden(kinds: [.plex], hasServers: false).contains(.streams))
    }

    @Test func aPageShownByHandNeedsNoApp() {
        var layout = SidebarLayout()
        layout.remove(.system)
        layout.add(.system)
        #expect(layout.visible(kinds: [], hasServers: false) == [.system])
    }

    @Test func reorderedItemsKeepTheirOrderAndRemovedOnesTheirPlace() {
        var layout = SidebarLayout()
        let kinds: Set<AppKind> = [.radarr, .plex]
        layout.reorder([.streams, .downloads, .calendar, .libraryHealth])
        #expect(layout.visible(kinds: kinds, hasServers: false) == [.streams, .downloads, .calendar, .libraryHealth])
        layout.remove(.downloads)
        #expect(layout.visible(kinds: kinds, hasServers: false) == [.streams, .calendar, .libraryHealth])
        layout.add(.downloads)
        #expect(layout.visible(kinds: kinds, hasServers: false) == [.streams, .downloads, .calendar, .libraryHealth])
    }

    /// A page never ordered by the user goes after the page it follows by default.
    @Test func aNewPageTakesItsDefaultPlaceInTheUsersOrder() {
        var layout = SidebarLayout()
        layout.reorder([.streams, .downloads])
        #expect(layout.visible(kinds: [.radarr, .plex, .prowlarr], hasServers: true)
            == [.servers, .streams, .indexers, .downloads, .calendar, .libraryHealth])
    }

    @Test func resetForgetsEveryChoice() {
        var layout = SidebarLayout()
        layout.reorder([.streams, .downloads])
        layout.remove(.streams)
        layout.add(.system)
        layout.reset()
        #expect(layout == SidebarLayout())
    }

    @Test func preferencesSavedBeforeTheSidebarStillLoad() throws {
        let old = try JSONDecoder().decode(BoardPrefs.self, from: Data(#"{"setup":"finished"}"#.utf8))
        #expect(old.sidebar == SidebarLayout())
        // An item a later version no longer has is dropped, not a reason to lose every preference.
        let odd = try JSONDecoder().decode(BoardPrefs.self, from: Data(#"{"setup":"finished","sidebar":{"order":["gone","streams"],"removed":["gone"]}}"#.utf8))
        #expect(odd.sidebar.order == [.streams])
        #expect(odd.setup == .finished)
    }
}
