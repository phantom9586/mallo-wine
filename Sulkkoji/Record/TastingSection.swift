import SwiftUI

struct TastingSection: View {
    @Bindable var draft: RecordDraft
    var focus: FocusState<RecordView.Focus?>.Binding

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            facts
            if !draft.isWish {
                VStack(spacing: 8) {
                    ForEach(draft.style.tasteAxes) { axis in
                        LevelBar(axis: axis, level: draft.tastes[axis] ?? 0, color: draft.style.color) { draft.tastes[axis] = $0 }
                    }
                }
                aromas
            }
        }
    }

    private var facts: some View {
        VStack(spacing: 0) {
            if draft.style.kind == .wine {
                row("빈티지", .vintage) { number("빈티지", \.vintage, .vintage, "2019", max: 4, focus: .vintage) }
                Divider()
                row("품종", .grape) { text("품종", \.grape, .grape, "네비올로", focus: .grape) }
                Divider()
                row("지역", .region) { text("지역", \.region, .region, "피에몬테", focus: .region) }
            } else {
                row("숙성 연수", .age) { number("숙성 연수", \.age, .age, "12", max: 2, focus: .age, suffix: "년") }
                Divider()
                row("도수", .abv) { ABVField(value: draft.binding(\.abv, .abv), focus: focus) }
                Divider()
                row("지역", .region) { text("지역", \.region, .region, "아일라", focus: .region) }
            }
        }
        .padding(.horizontal, 16)
        .pixelPanel()
    }

    private func row(_ title: String, _ field: RecordDraft.Field, @ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: 12) {
            Text(title).foregroundStyle(Color.fadedInk)
            if draft.fromLabel.contains(field) {
                PixelIcon(.scan)
                    .foregroundStyle(Color.fadedInk)
                    .accessibilityHidden(false)
                    .accessibilityElement()
                    .accessibilityLabel("라벨에서 읽음")
            }
            content()
                .foregroundStyle(Color.labelPaper)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(minHeight: 52)
    }

    private func placeholder(_ text: String) -> Text {
        Text(text).foregroundStyle(Color.mutedInk)
    }

    private func text(_ title: String, _ keyPath: ReferenceWritableKeyPath<RecordDraft, String>, _ field: RecordDraft.Field, _ example: String, focus target: RecordView.Focus) -> some View {
        TextField(title, text: draft.binding(keyPath, field), prompt: placeholder(example))
            .focused(focus, equals: target)
            .submitLabel(.done)
    }

    private func number(_ title: String, _ keyPath: ReferenceWritableKeyPath<RecordDraft, Int?>, _ field: RecordDraft.Field, _ example: String, max: Int, focus target: RecordView.Focus, suffix: String = "") -> some View {
        let value = draft.binding(keyPath, field)
        return HStack(spacing: 2) {
            TextField(title, text: Binding {
                value.wrappedValue.map(String.init) ?? ""
            } set: {
                value.wrappedValue = Format.digits($0, max: max)
            }, prompt: placeholder(example))
                .keyboardType(.numberPad)
                .monospacedDigit()
                .focused(focus, equals: target)
            if value.wrappedValue != nil { Text(suffix) }
        }
    }

    private var aromas: some View {
        VStack(alignment: .leading, spacing: 20) {
            ForEach(draft.style.aromaGroups) { group in
                VStack(alignment: .leading, spacing: 8) {
                    Text(group.title)
                        .font(.subheadline)
                        .foregroundStyle(Color.fadedInk)
                    FlowLayout {
                        ForEach(group.aromas, id: \.self) { aroma in
                            Chip(title: aroma, isOn: draft.aromas.contains(aroma)) {
                                draft.aromas.formSymmetricDifference([aroma])
                            }
                        }
                    }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: draft.aromas)
    }
}

/// 소수점을 쓰는 중에도 글자가 지워지지 않게 입력 문자열을 따로 들고 있는다.
private struct ABVField: View {
    @Binding var value: Double?
    var focus: FocusState<RecordView.Focus?>.Binding
    @State private var text = ""

    var body: some View {
        HStack(spacing: 2) {
            TextField("도수", text: $text, prompt: Text("43").foregroundStyle(Color.mutedInk))
                .keyboardType(.decimalPad)
                .monospacedDigit()
                .focused(focus, equals: .abv)
            if !text.isEmpty { Text("%") }
        }
        .onAppear { text = shown }
        .onChange(of: value) { if Double(text) != value { text = shown } }
        .onChange(of: text) { _, new in
            let clean = Format.decimal(new)
            guard clean == new else { text = clean; return }
            let parsed = Double(clean).map { min($0, 100) }
            if parsed != value { value = parsed }
        }
    }

    private var shown: String { value.map { $0.formatted(.number.precision(.fractionLength(0...1)).grouping(.never)) } ?? "" }
}
