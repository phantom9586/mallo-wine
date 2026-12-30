import SwiftUI

/// 이름으로 술을 찾아 고른다. 목록에 없으면 친 이름 그대로 적는다.
struct SearchView: View {
    @State var text: String
    let onPick: (CatalogDrink) -> Void
    let onName: (String) -> Void
    let onCamera: () -> Void
    let onClose: () -> Void

    @FocusState private var isSearching: Bool

    private var name: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                PixelIconButton("닫기", .close, action: onClose)
                SearchField(prompt: "술 이름", text: $text, focus: $isSearching)
                PixelIconButton("라벨 찍기", .camera, action: onCamera)
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 12)
            .background {
                Color.cellarDark
                    .overlay(alignment: .bottom) { Color.lifted.frame(height: 3) }
                    .ignoresSafeArea(edges: .top)
            }
            ScrollView {
                LazyVStack(spacing: 0) {
                    if !name.isEmpty { typedRow }
                    ForEach(DrinkCatalog.search(text)) { drink in
                        Button { onPick(drink) } label: { CatalogRow(drink: drink) }
                            .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .background(Color.cellar)
        .onAppear { isSearching = true }
    }

    private var typedRow: some View {
        Button { onName(name) } label: {
            HStack(spacing: 16) {
                PixelIcon(.plus).frame(width: 32)
                Text("‘\(name)’ 직접 적기").font(.headline).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Color.labelPaper)
            .padding(12)
            .frame(minHeight: 56)
            .pixelPanel(.lifted)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.vertical, 8)
    }
}

private struct CatalogRow: View {
    let drink: CatalogDrink

    var body: some View {
        HStack(spacing: 16) {
            PixelImage(image: PixelArt.sample(drink.style), dot: 2 / 3).padding(.horizontal, 5)
            VStack(alignment: .leading, spacing: 4) {
                Text(drink.name).font(.body.weight(.medium)).foregroundStyle(Color.labelPaper)
                Text([drink.english, drink.region].filter { !$0.isEmpty }.joined(separator: ", ")).font(.footnote).foregroundStyle(Color.fadedInk)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) { Color.raised.frame(height: 2) }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// 돋보기가 달린 도트 검색칸.
struct SearchField: View {
    let prompt: String
    @Binding var text: String
    var focus: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 10) {
            PixelIcon(.search, dot: 4 / 3).foregroundStyle(Color.mutedInk)
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(Color.mutedInk))
                .foregroundStyle(Color.labelPaper)
                .focused(focus)
                .submitLabel(.search)
                .autocorrectionDisabled()
            if !text.isEmpty {
                Button { text = "" } label: {
                    PixelIcon(.close, dot: 1).foregroundStyle(Color.fadedInk).frame(width: 32, height: 44).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("검색어 지우기")
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 48)
        .pixelPanel(.cellarDark)
        .contentShape(.rect)
        .onTapGesture { focus.wrappedValue = true }
    }
}
