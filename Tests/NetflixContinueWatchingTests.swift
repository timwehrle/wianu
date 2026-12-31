import Foundation
import Testing
import WebKit
@testable import Wianu

extension WebKitIntegrationTests {
    @Suite(.serialized)
    @MainActor
    struct NetflixContinueWatchingTests {
        @Test
        func `Netflix reads ordered GraphQL cache entries before a live browse update`() async throws {
            let fixture = VideoObserverFixture(pages: ["/browse": """
            <script>
            const ref = key => ({__ref: key});
            const card = (name, key) => ({
                __typename: 'PinotContinueWatchingEntityTreatment', displayString: name, unifiedEntity: ref(key)
            });
            const data = {
                ROOT_QUERY: {currentProfile: ref('profile'), 'pinotBrowsePage({"categoryId":null})': ref('page')},
                profile: {guid: 'a'},
                page: {'sections({"after":null,"first":8})': {edges: [{node: ref('shelf')}]}},
                shelf: {entities: {totalCount: 2, pageInfo: {hasNextPage: false, hasPreviousPage: false},
                    edges: [{node: ref('series')}, {node: ref('film')}]}},
                film: card('The Siege of Jadotville', 'movie'),
                movie: {__typename: 'Movie', videoId: 80041653, runtimeSec: 6505, bookmark: {position: 420}},
                series: card('Series', 'show'),
                show: {__typename: 'Show', videoId: 123, currentEpisode: ref('episode')},
                episode: {videoId: 789, runtimeSec: 100, bookmark: {position: 25}},
                unrelated: card('Unrelated', 'movie')
            };
            globalThis.netflix = {reactContext: {models: {graphql: {data}}}};
            </script>
            """], pageScript: """
            const node = {__typename: 'PinotContinueWatchingEntityTreatment', displayString: 'New',
                unifiedEntity: {__typename: 'Movie', videoId: 456}};
            const entities = {totalCount: 1, edges: [{node}]};
            globalThis.fetch = async (url, options) => {
                if (options?.body) {
                    return new Response(JSON.stringify({data: {unifiedEntities: [
                        {__typename: 'Show', videoId: 999, currentEpisode: {videoId: 321}},
                        {__typename: 'Show', videoId: 123, currentEpisode: {
                            videoId: 789, title: 'Second', number: 2, parentSeason: {number: 1}
                        }}
                    ]}}));
                }
                const page = {sections: {edges: [{node: {entities}}]}};
                return new Response(JSON.stringify({data: {currentProfile: {guid: 'a'}, page}}));
            };
            """, adapter: .netflix)
            defer { fixture.stop() }

            let queue = fixture.continueWatchingQueue
            try await fixture.load("/browse")
            try await fixture.waitUntil { queue.entries.count == 2 }
            #expect(queue.profileID == "a")
            #expect(queue.entries.map(\.id) == ["123", "80041653"])
            #expect(queue.entries.map(\.progress) == [0.25, 420.0 / 6505.0])
            #expect(queue.entries.first?.episode == nil)

            _ = try await fixture.webView.evaluateJavaScript("""
            void fetch('https://www.netflix.com/graphql', {method: 'POST', body: JSON.stringify({
                operationName: 'MiniModalQuery', variables: {unifiedEntityIds: ['Video:123', 'Video:999']}
            })});
            """)
            try await fixture.waitUntil { queue.entries.first?.episode == 2 }
            #expect(queue.entries.first?.season == 1)
            #expect(queue.entries.first?.episodeTitle == "Second")
            #expect(queue.entries.first?.progress == 0.25)
            #expect(queue.entries.map(\.id) == ["123", "80041653"])

            _ = try await fixture.webView.evaluateJavaScript("""
            void fetch('https://www.netflix.com/graphql?operationName=GetBrowsePage');
            """)
            try await fixture.waitUntil { queue.entries.map(\.id) == ["456"] }
        }

        @Test
        func `Netflix carousel cards alone cannot replace saved entries`() async throws {
            let fixture = VideoObserverFixture(pages: ["/browse": """
            <a data-uia="progress-card" href="https://www.netflix.com/title/111" aria-label="Visible"></a>
            <script>
            window.addEventListener('load', () => {
                document.querySelector('a').href = 'https://www.netflix.com/title/333';
                document.title = 'Carousel updated';
            });
            </script>
            """], adapter: .netflix)
            defer { fixture.stop() }

            let queue = fixture.continueWatchingQueue
            let source = try #require(URL(string: "https://www.netflix.com/browse"))
            queue.receive(json: """
            [{"id":"222","title":"Saved","url":"https://www.netflix.com/title/222"}]
            """, from: source)

            try await fixture.load("/browse")
            try await fixture.waitUntil { fixture.diagnostics.pageTitle == "Carousel updated" }
            #expect(queue.entries.map(\.id) == ["222"])
        }

        @Test(arguments: [
            ("totalCount: 2", ["333", "222"]),
            ("pageInfo: {hasNextPage: false}", ["333", "222"]),
            ("totalCount: 3, pageInfo: {hasNextPage: false}", ["333", "222", "111"]),
            ("totalCount: 2, pageInfo: {hasNextPage: true}", ["333", "222", "111"]),
            ("", ["333", "222", "111"])
        ])
        func `Netflix home refresh removes missing titles only for complete lists`(
            pagination: String, expectedIDs: [String]
        ) async throws {
            let fixture = VideoObserverFixture(pages: ["/browse": """
            <script>fetch('https://www.netflix.com/graphql?operationName=GetBrowsePage');</script>
            """], pageScript: """
            const edges = [333, 222].map(videoId => ({node: {
                __typename: 'PinotContinueWatchingEntityTreatment', displayString: 'Film ' + videoId,
                unifiedEntity: {__typename: 'Movie', videoId}
            }}));
            const entities = {edges, \(pagination)};
            const payload = {data: {currentProfile: {guid: 'a'}, page: {sections: {edges: [{node: {entities}}]}}}};
            globalThis.fetch = async () => new Response(JSON.stringify(payload));
            """, adapter: .netflix)
            defer { fixture.stop() }

            let queue = fixture.continueWatchingQueue
            let source = try #require(URL(string: "https://www.netflix.com/browse"))
            queue.receive(json: """
            {"profileID":"a","partial":false,"entries":[
              {"id":"111","title":"Old","url":"https://www.netflix.com/title/111"},
              {"id":"222","title":"Kept","url":"https://www.netflix.com/title/222","progress":0.4}]}
            """, from: source)
            try await fixture.load("/browse")
            try await fixture.waitUntil { queue.entries.contains { $0.id == "333" } }

            #expect(queue.entries.map(\.id) == expectedIDs)
            #expect(queue.entries.first { $0.id == "222" }?.progress == 0.4)
        }

        @Test(arguments: ["fetch", "xhr"])
        func `Netflix captures the current profile from browse responses`(transport: String) async throws {
            let fixture = VideoObserverFixture(pages: ["/browse": """
            <script>
            const body = JSON.stringify({operationName: 'GetBrowsePage'});
            if ('\(transport)' === 'fetch') {
                fetch('https://www.netflix.com/graphql', {method: 'POST', body});
            } else {
                const request = new XMLHttpRequest();
                request.open('POST', 'https://www.netflix.com/graphql');
                request.send(body);
            }
            </script>
            """], pageScript: """
            const payload = {data: {currentProfile: {guid: 'profile-a'}, page: {sections: {edges: [
                {node: {entities: {totalCount: 1, pageInfo: {hasNextPage: false}, edges: [
                    {node: {__typename: 'PinotContinueWatchingEntityTreatment', displayString: 'A Film',
                     unifiedEntity: {__typename: 'Movie', videoId: 123, runtimeSec: 200,
                       bookmark: {position: {parsedValue: 50}}}}}
                ]}}}
            ]}}}};
            globalThis.fetch = async () => new Response(JSON.stringify(payload));
            XMLHttpRequest.prototype.send = function() {
                Object.defineProperties(this, {
                    status: {value: 200}, responseURL: {value: 'https://www.netflix.com/graphql'},
                    responseText: {value: JSON.stringify(payload)}
                });
                this.dispatchEvent(new Event('load'));
            };
            """, adapter: .netflix)
            defer { fixture.stop() }

            try await fixture.load("/browse")
            try await fixture.waitUntil { fixture.continueWatchingQueue.entries.count == 1 }
            #expect(fixture.continueWatchingQueue.profileID == "profile-a")
            #expect(fixture.continueWatchingQueue.entries.first?.title == "A Film")
            #expect(fixture.continueWatchingQueue.entries.first?.progress == 0.25)
        }

        @Test
        func `Netflix ignores late browse responses and reads current episode details`() async throws {
            let fixture = VideoObserverFixture(pages: ["/browse": """
            <script>
            for (let i = 0; i < 2; i++) {
                const request = new XMLHttpRequest();
                request.open('GET', 'https://www.netflix.com/graphql?operationName=GetBrowsePage');
                request.send();
            }
            </script>
            """], pageScript: """
            const requests = [];
            XMLHttpRequest.prototype.send = function() { requests.push(this); };
            globalThis.respond = (index, guid, episode) => {
                const node = {__typename: 'PinotContinueWatchingEntityTreatment', displayString: 'Show',
                    unifiedEntity: {__typename: 'Show', videoId: 123, currentEpisode: {
                        title: 'Episode ' + episode, number: episode, parentSeason: {number: 1},
                        bookmark: {position: 25}, runtimeSec: 100
                    }}};
                const entities = {totalCount: 1, edges: [{node}]};
                const page = {sections: {edges: [{node: {entities}}]}};
                Object.defineProperties(requests[index], {
                    status: {value: 200}, responseURL: {value: 'https://www.netflix.com/graphql'},
                    responseText: {value: JSON.stringify({data: {currentProfile: {guid}, page}})}
                });
                requests[index].dispatchEvent(new Event('load'));
                document.title = 'Delivered ' + guid;
            };
            """, adapter: .netflix)
            defer { fixture.stop() }

            try await fixture.load("/browse")
            let queue = fixture.continueWatchingQueue
            _ = try await fixture.webView.evaluateJavaScript("respond(1, 'current', 2)")
            try await fixture.waitUntil { queue.profileID == "current" && queue.entries.count == 1 }
            _ = try await fixture.webView.evaluateJavaScript("respond(0, 'old', 1)")
            try await fixture.waitUntil { fixture.diagnostics.pageTitle == "Delivered old" }
            #expect(queue.profileID == "current")
            #expect(queue.entries.first?.season == 1)
            #expect(queue.entries.first?.episode == 2)
            #expect(queue.entries.first?.episodeTitle == "Episode 2")
            #expect(queue.entries.first?.progress == 0.25)
        }
    }
}

@MainActor
struct NetflixContinueWatchingPersistenceTests {
    @Test
    func `Netflix preserves progress while labeling an episode and resets it for a new ID`() throws {
        let queue = ContinueWatchingController(adapter: .netflix)
        let url = try #require(URL(string: "https://www.netflix.com/browse"))
        queue.receive(json: """
        [{"id":"123","title":"Series","url":"https://www.netflix.com/title/123","episodeID":"456",
          "episodeMetadataKnown":false,"progress":0.5}]
        """, from: url)
        queue.receive(json: """
        [{"id":"123","title":"Series","url":"https://www.netflix.com/title/123","episodeID":"456",
          "episodeMetadataKnown":true,"season":1,"episode":2}]
        """, from: url)
        #expect(queue.entries.first?.progress == 0.5)
        #expect(queue.entries.first?.episode == 2)
        queue.receive(json: """
        [{"id":"123","title":"Series","url":"https://www.netflix.com/title/123","episodeID":"789",
          "episodeMetadataKnown":false}]
        """, from: url)
        #expect(queue.entries.first?.episodeID == "789")
        #expect(queue.entries.first?.season == nil)
        #expect(queue.entries.first?.episode == nil)
        #expect(queue.entries.first?.progress == nil)
    }

    @Test
    func `Netflix retains episode details across snapshots and replaces them for a new episode`() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = JSONFileStore<ContinueWatchingSnapshot?>(
            fileName: "netflix.json", folderName: "queues", baseDirectory: directory
        )
        let url = try #require(URL(string: "https://www.netflix.com/browse"))
        let controller = ContinueWatchingController(adapter: .netflix, fileStore: store)
        controller.receive(json: """
        [{"id":"123","title":"A Show","url":"https://www.netflix.com/title/123",
          "episodeMetadataKnown":true,"season":1,"episode":1,"episodeTitle":"First","progress":0.4}]
        """, from: url)
        controller.receive(json: """
        [{"id":"123","title":"A Show","url":"https://www.netflix.com/title/123","episodeMetadataKnown":false}]
        """, from: url)

        let restored = ContinueWatchingController(adapter: .netflix, fileStore: store)
        #expect(restored.entries.first?.season == 1)
        #expect(restored.entries.first?.episode == 1)
        #expect(restored.entries.first?.episodeTitle == "First")
        #expect(restored.entries.first?.progress == 0.4)

        restored.receive(json: """
        [{"id":"123","title":"A Show","url":"https://www.netflix.com/title/123",
          "episodeMetadataKnown":true,"season":1,"episode":2,"episodeTitle":"Second"}]
        """, from: url)
        #expect(restored.entries.first?.episode == 2)
        #expect(restored.entries.first?.episodeTitle == "Second")
        #expect(restored.entries.first?.progress == nil)

        restored.receive(json: """
        [{"id":"123","title":"A Show","url":"https://www.netflix.com/title/123",
          "episodeMetadataKnown":true}]
        """, from: url)
        #expect(restored.entries.first?.season == nil)
        #expect(restored.entries.first?.episode == nil)
        #expect(restored.entries.first?.episodeTitle == nil)
    }

    @Test
    func `Netflix retains saved progress when a later snapshot omits it`() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = JSONFileStore<ContinueWatchingSnapshot?>(
            fileName: "netflix.json", folderName: "queues", baseDirectory: directory
        )
        let url = try #require(URL(string: "https://www.netflix.com/browse"))
        let controller = ContinueWatchingController(adapter: .netflix, fileStore: store)
        controller.receive(json: """
        [{"id":"123","title":"A Show","url":"https://www.netflix.com/watch/123","progress":0.4}]
        """, from: url)
        controller.receive(json: """
        [{"id":"123","title":"A Show","url":"https://www.netflix.com/watch/123"},
         {"id":"456","title":"Another","url":"https://www.netflix.com/watch/456"}]
        """, from: url)

        let restored = ContinueWatchingController(adapter: .netflix, fileStore: store)
        #expect(restored.entries.map(\.progress) == [0.4, nil])

        restored.receive(json: """
        [{"id":"123","title":"A Show","url":"https://www.netflix.com/watch/123","progress":0}]
        """, from: url)
        #expect(restored.entries.first?.progress == 0)

        restored.receive(json: "[]", from: url)
        #expect(restored.entries.isEmpty)
    }
}
