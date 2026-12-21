import SwiftUI

struct CityFeedView: View {
    @State private var feed: Feed = .haberler
    @State private var posts: [Feed: [WPPost]] = [:]
    @State private var pages: [Feed: Int] = [:]
    @State private var loading = false
    @State private var error = false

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
                    if items.isEmpty && loading {
                        ProgressView().frame(maxWidth: .infinity)
                    } else if items.isEmpty && error {
                        ContentUnavailableView("Yüklenemedi", systemImage: "wifi.slash",
                                               description: Text("unye.bel.tr şu an cevap vermiyor."))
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
            .task(id: feed) { if posts[feed] == nil { await reload() } }
        }
    }

    private func reload() async {
        loading = true
        defer { loading = false }
        do {
            posts[feed] = try await BelediyeService.posts(feed)
            pages[feed] = 1
            error = false
        } catch {
            self.error = true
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
