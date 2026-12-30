import SwiftData
import SwiftUI

/// 한 번 마신 기록을 더하거나 고치는 작은 화면.
struct SipSheet: View {
    let drink: Drink
    /// 고칠 기록의 자리. 비어 있으면 새로 마신 것.
    let index: Int?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var sip: Sip
    @State private var height: CGFloat = 380
    @State private var confirmsDelete = false
    /// 저장이나 삭제가 안 됐을 때 알림 제목.
    @State private var failure: String?
    @State private var isDone = false
    @State private var savedCount = 0
    @FocusState private var focus: RecordView.Focus?

    init(drink: Drink, index: Int?, sip: Sip) {
        self.drink = drink
        self.index = index
        _sip = State(initialValue: sip)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(spacing: 12) {
                    Text(drink.name)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Color.labelPaper)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    if index != nil, drink.sips.count > 1 {
                        PixelIconButton("이 날 기록 지우기", .trash) { confirmsDelete = true }
                            .confirmationDialog("이 날 기록을 지울까요?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                                Button("기록 지우기", role: .destructive) { save(orFail: "지우지 못했어요") { if let index { $0.remove(at: index) } } }
                            }
                    }
                }
                StarInput(rating: $sip.rating, color: drink.style.color)
                VStack(spacing: 8) {
                    PriceField(price: $sip.price, unit: $sip.unit, focus: $focus)
                    DrankAtField(title: "마신 날", date: $sip.date, color: drink.style.color)
                }
                Button("저장") {
                    save(orFail: "저장하지 못했어요") { if let index { $0[index] = sip } else { $0.insert(sip, at: 0) } }
                }
                .buttonStyle(PixelTextButtonStyle())
            }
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
        .sensoryFeedback(.success, trigger: savedCount)
        .alert(failure ?? "", isPresented: Binding { failure != nil } set: { if !$0 { failure = nil } }) {} message: {
            Text("기록은 그대로 있어요. 아이폰 저장 공간을 확인하고 다시 해 주세요.")
        }
    }

    private func save(orFail title: String, _ change: (inout [Sip]) -> Void) {
        // 화면이 닫히는 동안 한 번 더 눌러도 두 번 저장하지 않는다.
        guard !isDone else { return }
        var sips = drink.sips
        change(&sips)
        drink.sips = sips
        do {
            try context.save()
        } catch {
            context.rollback()
            failure = title
            return
        }
        isDone = true
        savedCount += 1
        dismiss()
    }
}

struct PriceField: View {
    @Binding var price: Int?
    @Binding var unit: PriceUnit
    var focus: FocusState<RecordView.Focus?>.Binding
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // 큰 글자에서는 긴 가격이 잘리지 않게 두 줄로 놓는다.
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 20)) : AnyLayout(HStackLayout(spacing: 16))
        layout {
            HStack(spacing: 4) {
                TextField("가격", text: Binding {
                    price.map(Format.won) ?? ""
                } set: {
                    price = Format.digits($0, max: 9)
                }, prompt: Text("가격").foregroundStyle(Color.mutedInk))
                    .font(.title2.weight(.semibold).monospacedDigit())
                    .keyboardType(.numberPad)
                    .focused(focus, equals: .price)
                    .fixedSize()
                if price != nil {
                    Text("원").font(.title3).foregroundStyle(Color.fadedInk)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            PixelSegments(options: PriceUnit.allCases.map { ($0, $0.title) }, selection: $unit)
                .frame(width: 104)
                .padding(.vertical, -10)
        }
        .foregroundStyle(Color.labelPaper)
        .fieldSurface()
        .onTapGesture { focus.wrappedValue = .price }
    }
}

struct DrankAtField: View {
    let title: String
    @Binding var date: Date
    let color: Color

    var body: some View {
        DatePicker(title, selection: $date, in: ...Date.now, displayedComponents: .date)
            .foregroundStyle(Color.labelPaper)
            .environment(\.locale, Locale(identifier: "ko_KR"))
            .tint(color)
            .padding(.leading, 16)
            .padding(.trailing, 8)
            .padding(.vertical, 8)
            .pixelPanel()
    }
}
