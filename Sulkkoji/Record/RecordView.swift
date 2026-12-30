import PhotosUI
import SwiftData
import SwiftUI

/// 새 술을 담는 첫 화면.
enum AddStart: Identifiable {
    case camera
    case search(String)
    var id: Bool { if case .camera = self { true } else { false } }
}

/// ＋를 눌렀을 때: 라벨을 찍거나 이름으로 찾고, 이어서 기록.
struct AddFlow: View {
    /// 마시고 싶은 술만 보던 중이면 그쪽으로 시작한다.
    let startsAsWish: Bool
    @State var start: AddStart
    let onSaved: (Drink) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: RecordDraft?

    var body: some View {
        if let draft {
            RecordView(draft: draft, editing: nil, onSaved: onSaved)
        } else if case .search(let text) = start {
            SearchView(
                text: text,
                onPick: { draft = RecordDraft($0, isWish: startsAsWish) },
                onName: { name in
                    let new = RecordDraft(isWish: startsAsWish)
                    new.binding(\.name, .name).wrappedValue = name
                    draft = new
                },
                onCamera: { start = .camera },
                onClose: { dismiss() }
            )
        } else {
            CameraView(
                onPhoto: { data in
                    guard draft == nil else { return }
                    let new = RecordDraft(isWish: startsAsWish)
                    new.loadPhoto { data }
                    draft = new
                },
                onSearch: { start = .search("") },
                onClose: { dismiss() }
            )
        }
    }
}

struct RecordView: View {
    @Bindable var draft: RecordDraft
    /// 비어 있으면 새 기록.
    let editing: Drink?
    var onSaved: (Drink) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var showsTasting = false
    @State private var pickedItem: PhotosPickerItem?
    @State private var picksPhoto = false
    @State private var confirmsDiscard = false
    @State private var savedCount = 0
    @State private var saveFailed = false
    @State private var changed = false
    @FocusState private var focus: Focus?

    enum Focus { case name, price, note, grape, region, vintage, age, abv }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    stage
                    if draft.sipCount == 1 { wishOrDrunk }
                    nameAndStyle
                    if !draft.isWish {
                        VStack(alignment: .leading, spacing: 16) {
                            if draft.sipCount > 1 {
                                Text("마지막으로 마신 날의 별점과 가격이에요").font(.subheadline).foregroundStyle(Color.fadedInk)
                            }
                            StarInput(rating: $draft.rating, color: draft.style.color)
                        }
                    }
                    VStack(spacing: 8) {
                        PriceField(price: $draft.price, unit: $draft.priceUnit, focus: $focus)
                        note
                        if !draft.isWish {
                            DrankAtField(title: draft.sipCount > 1 ? "마지막으로 마신 날" : "마신 날", date: $draft.drankAt, color: draft.style.color)
                        }
                    }
                    tasting
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.cellar)
            .safeAreaInset(edge: .bottom) {
                if focus == nil {
                    Button("저장", action: save)
                        .buttonStyle(PixelTextButtonStyle())
                        .disabled(!draft.canSave)
                        .padding(.horizontal, 20)
                        .padding(.top, 12)
                        .padding(.bottom, 4)
                        .background {
                            Color.cellarDark
                                .overlay(alignment: .top) { Color.lifted.frame(height: 3) }
                                .ignoresSafeArea()
                        }
                } else {
                    // 숫자 키패드에는 닫는 키가 없어서 늘 키보드 위에 붙여 둔다.
                    Button { focus = nil } label: {
                        Text("완료").font(.headline).padding(.horizontal, 20).frame(minHeight: 44)
                    }
                    .buttonStyle(PixelButtonStyle(isPrimary: true))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }
            }
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
        .photosPicker(isPresented: $picksPhoto, selection: $pickedItem, matching: .images)
        .onChange(of: pickedItem) { _, item in
            guard let item else { return }
            changed = true
            // 비워 둬야 같은 사진을 다시 고를 수 있다.
            pickedItem = nil
            draft.loadPhoto { try? await item.loadTransferable(type: Data.self) }
        }
        .onChange(of: draft.rating) { changed = true }
        .onChange(of: focus) { if focus != nil { changed = true } }
        .onChange(of: draft.tastes) { changed = true }
        .onChange(of: draft.aromas) { changed = true }
        .onChange(of: draft.drankAt) { changed = true }
        .onChange(of: draft.priceUnit) { changed = true }
        .alert("저장하지 못했어요", isPresented: $saveFailed) {} message: {
            Text("적은 내용은 그대로 있어요. 아이폰 저장 공간을 확인하고 다시 저장해 주세요.")
        }
        .sensoryFeedback(.success, trigger: savedCount)
        .onAppear { showsTasting = editing != nil }
    }

    // MARK: 사진

    /// 적는 대로 바뀌는 카드. 누르면 사진을 고른다.
    private var stage: some View {
        VStack(spacing: 12) {
            Menu {
                Button("사진 고르기", systemImage: "photo.on.rectangle") { picksPhoto = true }
                if draft.photo != nil || draft.isLoadingPhoto {
                    Button("사진 빼기", systemImage: "trash", role: .destructive) {
                        draft.removePhoto()
                        changed = true
                    }
                }
            } label: {
                CardFace(draft: draft, dot: 7 / 3)
                    .overlay(alignment: .bottomTrailing) {
                        PixelIcon(.camera, dot: 5 / 3)
                            .foregroundStyle(Color.cellarDark)
                            .padding(10)
                            .background { PixelBox().fill(Color.labelPaper) }
                            .offset(x: 12, y: 8)
                    }
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(draft.photo == nil ? "사진 추가" : "사진 바꾸기")
            labelStatus
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 16)
        .padding(.bottom, 20)
        .background {
            PixelTile(image: PixelTile.wall, dot: 3)
                .overlay(alignment: .bottom) { PixelTile(image: PixelTile.shelf, dot: 2).frame(height: 28) }
                .padding(.horizontal, -20)
                .padding(.top, -400)
        }
        .overlay(alignment: .topLeading) {
            PixelIconButton("닫기", .close) {
                if changed || (editing == nil && (draft.photo != nil || draft.isLoadingPhoto)) { confirmsDiscard = true } else { dismiss() }
            }
            .confirmationDialog("저장하지 않고 닫을까요?", isPresented: $confirmsDiscard, titleVisibility: .visible) {
                Button("저장 안 함", role: .destructive) { dismiss() }
            }
            .padding(.top, 4)
        }
    }

    @ViewBuilder private var labelStatus: some View {
        if draft.isLoadingPhoto {
            status("사진 불러오는 중")
        } else if draft.photoFailed {
            status("사진을 못 불러왔어요")
        } else if draft.isReadingLabel {
            status("라벨 읽는 중")
        } else if !draft.fromLabel.isEmpty {
            status("라벨에서 읽었어요")
        } else if draft.labelWasUnreadable {
            status("라벨을 못 읽었어요")
        }
    }

    private func status(_ text: String) -> some View {
        HStack(spacing: 8) {
            PixelIcon(.scan)
            Text(text).font(.footnote)
        }
        .foregroundStyle(Color.labelPaper)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .pixelPanel(.cellarDark)
        .transition(.opacity)
    }

    // MARK: 이름과 종류

    /// 여러 번 마신 술은 되돌릴 일이 없어서 안 보여준다.
    private var wishOrDrunk: some View {
        PixelSegments(options: [(false, "마셨어요"), (true, "마시고 싶어요")], selection: Binding {
            draft.isWish
        } set: { isWish in
            guard isWish != draft.isWish else { return }
            withAnimation(.settle) { draft.isWish = isWish }
            // 바꾸면 오늘 마신 것, 오늘 담은 것으로 시작한다.
            if let editing { draft.drankAt = isWish == editing.isWish ? editing.drankAt : .now }
            changed = true
        })
    }

    private var nameAndStyle: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                TextField("이름", text: draft.binding(\.name, .name), prompt: Text("술 이름").foregroundStyle(Color.mutedInk), axis: .vertical)
                    .font(.title.weight(.semibold))
                    .foregroundStyle(Color.labelPaper)
                    .focused($focus, equals: .name)
                    .submitLabel(.done)
                    .onChange(of: draft.name) { _, name in
                        // 여러 줄 입력칸에서 줄바꿈은 입력 끝으로 본다.
                        if name.contains("\n") {
                            draft.name = name.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
                            focus = nil
                        }
                    }
                // 읽는 동안 자리를 잡아 둬서, 값이 들어올 때 아래 별이 밀리지 않게 한다.
                if !showsTasting, draft.isReadingLabel || draft.factLine != nil {
                    Text(draft.factLine ?? " ").foregroundStyle(Color.fadedInk)
                }
            }
            PixelSegments(options: DrinkKind.allCases.map { ($0, $0.title) }, selection: Binding {
                draft.style.kind
            } set: { kind in
                guard kind != draft.style.kind else { return }
                withAnimation(.settle) { draft.binding(\.style, .style).wrappedValue = kind.styles[0] }
                changed = true
            })
            HStack(spacing: 4) {
                ForEach(draft.style.kind.styles) { style in
                    let isOn = draft.style == style
                    Button {
                        withAnimation(.settle) { draft.binding(\.style, .style).wrappedValue = style }
                        changed = true
                    } label: {
                        VStack(spacing: 6) {
                            PixelImage(image: PixelArt.sample(style), dot: 1)
                            Text(style.title)
                                .font(.caption)
                                .foregroundStyle(isOn ? Color.labelPaper : .fadedInk)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                        }
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                        .background { if isOn { PixelBox().fill(Color.lifted) } }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(style.title)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .sensoryFeedback(.selection, trigger: draft.style)
        }
    }

    // MARK: 메모

    private var note: some View {
        TextField("메모", text: $draft.note, prompt: Text("한 줄 메모").foregroundStyle(Color.mutedInk), axis: .vertical)
            .lineLimit(1...8)
            .foregroundStyle(Color.labelPaper)
            .focused($focus, equals: .note)
            .fieldSurface()
            .onTapGesture { focus = .note }
    }

    // MARK: 맛

    private var tasting: some View {
        VStack(alignment: .leading, spacing: 24) {
            Button {
                withAnimation(.settle) { showsTasting.toggle() }
            } label: {
                HStack {
                    Text(draft.isWish ? "자세히" : "맛 자세히").font(.headline)
                    Spacer()
                    PixelIcon(.chevron, dot: 4 / 3)
                        .foregroundStyle(Color.fadedInk)
                        .rotationEffect(.degrees(showsTasting ? 180 : 0))
                }
                .foregroundStyle(Color.labelPaper)
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(showsTasting ? "펼쳐짐" : "접힘")
            if showsTasting {
                TastingSection(draft: draft, focus: $focus)
            }
        }
    }

    private func save() {
        // 화면이 닫히는 동안 한 번 더 눌러도 두 번 저장하지 않는다.
        guard savedCount == 0 else { return }
        let drink = editing ?? Drink()
        draft.write(to: drink)
        if editing == nil { context.insert(drink) }
        do {
            try context.save()
        } catch {
            context.rollback()
            saveFailed = true
            return
        }
        savedCount += 1
        onSaved(drink)
        dismiss()
    }
}

extension RecordDraft {
    /// 접힌 상태에서 이름 밑에 보여주는 요약.
    var factLine: String? {
        let facts: [String?] = style.kind == .wine
            ? [vintage.map(String.init), region, grape]
            : [age.map { "\($0)년" }, abv.map(Format.abv), region]
        let shown = facts.compactMap(\.self).filter { !$0.isEmpty }
        return shown.isEmpty ? nil : shown.joined(separator: ", ")
    }
}

extension View {
    func fieldSurface() -> some View {
        padding(.horizontal, 16)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .pixelPanel()
            .contentShape(.rect)
    }
}
