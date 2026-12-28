import SwiftUI

struct CityFeedView: View {
    /// Feeds older than this are fetched again when the screen comes back into view.
    private static let maxAge: TimeInterval = 60 * 60

    private struct RefreshTrigger: Equatable {
        let feed: Feed
        let isActive: Bool
    }

    @Environment(\.scenePhase) private var scenePhase
    @State private var feed: Feed = .haberler
    @State private var posts: [Feed: [WPPost]] = [:]
    @State private var pages: [Feed: Int] = [:]
    @State private var lastLoaded: [Feed: Date] = [:]
    @State private var failed: Set<Feed> = []
    @State private var loading = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Akış", selection: $feed) {
                        ForEach(Feed.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(.init())
                }

                Section {
                    let items = posts[feed] ?? []
                    if items.isEmpty && failed.contains(feed) {
                        ContentUnavailableView("Yüklenemedi", systemImage: "wifi.slash",
                                               description: Text("unye.bel.tr şu an cevap vermiyor."))
                    } else if posts[feed] == nil {
                        ProgressView().frame(maxWidth: .infinity)
                    } else {
                        ForEach(items) { post in
                            NavigationLink(value: post) {
                                PostRow(post: post, showsImage: feed == .haberler || feed == .etkinlikler)
                            }
                            .listRowBackground(Theme.card)
                            .onAppear { if post == items.last { Task { await loadMore() } } }
                        }
                    }
                } footer: {
                    Text("Kaynak: Ünye Belediyesi (unye.bel.tr)")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle(feed.title)
            .navigationDestination(for: WPPost.self) { PostDetailView(post: $0) }
            .refreshable { await reload() }
            // Runs on appearance, on feed change and when the app becomes active again.
            .task(id: RefreshTrigger(feed: feed, isActive: scenePhase == .active)) {
                if scenePhase == .active { await reloadIfStale() }
            }
        }
    }

    private func reloadIfStale() async {
        if let last = lastLoaded[feed], Date.now.timeIntervalSince(last) < Self.maxAge { return }
        await reload()
    }

    private func reload() async {
        let current = feed // the selection may change while the request is in flight
        loading = true
        defer { loading = false }
        failed.remove(current)
        do {
            posts[current] = try await BelediyeService.posts(current)
            pages[current] = 1
            lastLoaded[current] = .now
        } catch {
            // Cancelled by a feed or tab switch: not a failure.
            guard !Task.isCancelled else { return }
            guard (posts[current] ?? []).isEmpty else { return }
            // Show the saved response; lastLoaded stays unset so the next appearance tries again.
            let saved = try? await BelediyeService.posts(current, fresh: false)
            guard !Task.isCancelled else { return }
            if let saved {
                posts[current] = saved
                pages[current] = 1
            } else {
                failed.insert(current)
            }
        }
    }

    private func loadMore() async {
        guard !loading, let page = pages[feed], page > 0 else { return }
        loading = true
        defer { loading = false }
        let current = feed
        guard let more = try? await BelediyeService.posts(current, page: page + 1), !more.isEmpty else {
            pages[current] = 0 // no more pages
            return
        }
        posts[current, default: []].append(contentsOf: more)
        pages[current] = page + 1
    }
}

struct PostRow: View {
    let post: WPPost
    var showsImage = true

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if showsImage, let url = post.imageURL(size: "thumbnail") {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Color.secondary.opacity(0.15)
                }
                .frame(width: 64, height: 64)
                .clipShape(.rect(cornerRadius: 10))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(post.titleText.capitalizedTurkishIfShouting)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(3)
                if !post.excerptText.isEmpty {
                    Text(post.excerptText).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                }
                if let date = post.publishedAt {
                    Text(date, format: .relative(presentation: .named))
                        .font(.caption).foregroundStyle(.tertiary)
                }
            }
        }
    }
}

struct PostDetailView: View {
    let post: WPPost

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let url = post.imageURL(size: "large") {
                    AsyncImage(url: url) { image in
                        image.resizable().scaledToFit()
                    } placeholder: {
                        Color.secondary.opacity(0.1).frame(height: 220)
                    }
                    .clipShape(.rect(cornerRadius: 16))
                }
                Text(post.titleText.capitalizedTurkishIfShouting).font(.title2.bold())
                if let date = post.publishedAt {
                    Text(date.formatted(date: .long, time: .shortened))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Text(post.bodyText.isEmpty ? post.excerptText : post.bodyText)
                    .font(.body)
                    .textSelection(.enabled)
                if let url = post.url {
                    Link(destination: url) {
                        Label("unye.bel.tr'de aç", systemImage: "safari")
                    }
                    .padding(.top, 8)
                }
            }
            .padding()
        }
        .background(Theme.background)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let url = post.url {
                ShareLink(item: url)
            }
        }
    }
}
