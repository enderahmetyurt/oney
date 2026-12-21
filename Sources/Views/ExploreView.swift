import SwiftUI

struct ExploreView: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Günlük hayat", systemImage: "calendar")
                            .font(.title3.bold())
                            .foregroundStyle(Theme.hazel)
                            .padding(.horizontal)
                        DailyShortcuts()
                    }
                    ForEach(GuideCategory.allCases) { category in
                        GuideShelf(category: category)
                    }
                    Text("İçerik: Ünye Belediyesi şehir rehberi")
                        .font(.footnote).foregroundStyle(.secondary)
                        .padding(.horizontal)
                }
                .padding(.vertical)
            }
            .background(Theme.background)
            .navigationTitle("Ünye'yi keşfet")
            .navigationDestination(for: WPPost.self) { PostDetailView(post: $0) }
            .navigationDestination(for: OutageRoute.self) { OutagesView(initialSelection: $0.selected) }
            .dailyDestinations()
        }
    }
}

private struct GuideShelf: View {
    let category: GuideCategory
    @State private var items: [WPPost]?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(category.title, systemImage: category.symbol)
                .font(.title3.bold())
                .foregroundStyle(Theme.hazel)
                .padding(.horizontal)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    if let items {
                        ForEach(items) { post in
                            NavigationLink(value: post) { GuideCard(post: post) }
                                .buttonStyle(.plain)
                        }
                    } else {
                        ForEach(0..<3, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 16).fill(.secondary.opacity(0.12))
                                .frame(width: 220, height: 200)
                        }
                    }
                }
                .padding(.horizontal)
            }
        }
        .task { if items == nil { items = (try? await BelediyeService.guide(category)) ?? [] } }
    }
}

private struct GuideCard: View {
    let post: WPPost

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            AsyncImage(url: post.imageURL()) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                ZStack {
                    Theme.sand.opacity(0.15)
                    Image(systemName: "photo").foregroundStyle(.secondary)
                }
            }
            .frame(width: 220, height: 140)
            .clipShape(.rect(cornerRadius: 16))
            Text(post.titleText.capitalizedTurkishIfShouting)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
                .frame(width: 220, alignment: .leading)
        }
    }
}
