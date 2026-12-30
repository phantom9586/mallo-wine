import SafariServices
import SwiftData
import SwiftUI

/// 데일리샷 검색 화면을 앱 안에서 연다. 가격은 보고 직접 적는다.
struct DailyshotButton: View {
    let name: String
    @State private var isOpen = false

    nonisolated static func search(_ name: String) -> URL {
        URL(string: "https://dailyshot.co/m/search/result")!
            .appending(queryItems: [URLQueryItem(name: "q", value: name.trimmingCharacters(in: .whitespacesAndNewlines))])
    }

    var body: some View {
        Button("데일리샷에서 가격 보기") { isOpen = true }
            .buttonStyle(PixelTextButtonStyle(isPrimary: false))
            .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .fullScreenCover(isPresented: $isOpen) { SafariPage(url: Self.search(name)).ignoresSafeArea() }
    }
}

private struct SafariPage: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController { SFSafariViewController(url: url) }
    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

/// 마시고 싶은 술의 가격을 알아보고 적는 작은 화면.
struct WishPriceSheet: View {
    let drink: Drink

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var price: Int?
    @State private var unit: PriceUnit
    @State private var saveFailed = false
    @FocusState private var focus: RecordView.Focus?

    init(drink: Drink) {
        self.drink = drink
        _price = State(initialValue: drink.price)
        _unit = State(initialValue: drink.priceUnit)
    }

    var body: some View {
        SmallSheet {
            Text(drink.name)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.labelPaper)
                .lineLimit(2)
            VStack(spacing: 8) {
                PriceField(price: $price, unit: $unit, focus: $focus)
                DailyshotButton(name: drink.name)
            }
            Button("저장", action: save).buttonStyle(PixelTextButtonStyle())
        }
        .alert("저장하지 못했어요", isPresented: $saveFailed) {} message: {
            Text("기록은 그대로 있어요. 아이폰 저장 공간을 확인하고 다시 해 주세요.")
        }
    }

    private func save() {
        (drink.price, drink.priceUnit) = (price, unit)
        do {
            try context.save()
            dismiss()
        } catch {
            context.rollback()
            saveFailed = true
        }
    }
}

/// 내용만큼만 올라오는 화면.
struct SmallSheet<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var height: CGFloat = 380

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 28)
                .padding(.bottom, 8)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(0)
        .presentationBackground { Color.cellar.overlay(alignment: .top) { Color.lifted.frame(height: 3) }.ignoresSafeArea() }
    }
}
