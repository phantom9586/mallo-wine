@preconcurrency import AVFoundation
import PhotosUI
import SwiftUI

struct CameraView: View {
    let onPhoto: (Data) async -> Void
    let onSearch: () -> Void
    let onClose: () -> Void

    @State private var camera = Camera()
    @State private var state = CameraState.starting
    @State private var pickedItem: PhotosPickerItem?
    @State private var torchOn = false
    @State private var shots = 0
    @State private var isCapturing = false
    @Environment(\.openURL) private var openURL

    enum CameraState { case starting, ready, denied, missing }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            viewfinder
            controls
        }
        .background(Color.cellar)
        .task {
            state = await camera.start()
        }
        .task(priority: .utility) { await LabelReader.warmUp() }
        .onDisappear { camera.stop() }
        .onChange(of: pickedItem) { _, item in
            guard let item else { return }
            // 비워 둬야 못 불러온 사진을 다시 고를 수 있다.
            pickedItem = nil
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) { await onPhoto(data) }
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: shots)
    }

    private var topBar: some View {
        HStack {
            PixelIconButton("닫기", .close, action: onClose)
            Spacer()
            if state == .ready, camera.hasTorch {
                Button {
                    torchOn.toggle()
                    camera.setTorch(torchOn)
                } label: {
                    PixelIcon(.torch).frame(width: 44, height: 44)
                }
                .buttonStyle(PixelButtonStyle(isPrimary: torchOn))
                .accessibilityLabel(torchOn ? "조명 끄기" : "조명 켜기")
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 4)
    }

    private var viewfinder: some View {
        // 사진과 같은 3:4라서 보이는 그대로 찍힌다.
        Color.raised
            .aspectRatio(3 / 4, contentMode: .fit)
            .overlay {
                switch state {
                case .starting: EmptyView()
                case .ready:
                    CameraPreview(session: camera.session) { camera.focus(at: $0) }
                        .overlay {
                            // 병을 맞출 자리.
                            LabelCorners()
                                .fill(Color.labelPaper)
                                .padding(.horizontal, 96)
                                .padding(.top, 20)
                                .padding(.bottom, 64)
                                .allowsHitTesting(false)
                        }
                        .overlay(alignment: .bottom) {
                            Text("병 전체를 찍으면 선반에 그 병이 놓여요")
                                .font(.footnote)
                                .multilineTextAlignment(.center)
                                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                                .foregroundStyle(Color.labelPaper)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .pixelPanel(.cellarDark)
                                .padding(12)
                                .allowsHitTesting(false)
                        }
                        .accessibilityLabel("병 전체가 나오고 라벨이 보이게 찍어 주세요.")
                case .denied:
                    message("카메라가 꺼져 있어요") {
                        Button { openURL(URL(string: UIApplication.openSettingsURLString)!) } label: {
                            Text("설정 열기").font(.headline).padding(.horizontal, 20).frame(minHeight: 48)
                        }
                        .buttonStyle(PixelButtonStyle(isPrimary: true))
                    }
                case .missing:
                    message("이 기기에는 카메라가 없어요") {}
                }
            }
            .clipped()
            .frame(maxHeight: .infinity, alignment: .top)
    }

    private func message(_ title: String, @ViewBuilder action: () -> some View) -> some View {
        VStack(spacing: 20) {
            PixelIcon(.camera, dot: 5).foregroundStyle(Color.lifted)
            Text(title).font(.headline).foregroundStyle(Color.labelPaper)
            action()
        }
        .padding(24)
    }

    private var controls: some View {
        HStack {
            PhotosPicker(selection: $pickedItem, matching: .images) {
                SideLabel(title: "사진 고르기", glyph: .photo)
            }
            .buttonStyle(.plain)
            Button(action: shoot) {
                PixelIcon(.camera, dot: 3).frame(width: 88, height: 68)
            }
            .buttonStyle(PixelButtonStyle(isPrimary: true))
            .disabled(state != .ready || isCapturing)
            .accessibilityLabel("찍기")
            Button(action: onSearch) { SideLabel(title: "이름으로 찾기", glyph: .search) }
                .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 20)
    }

    private func shoot() {
        isCapturing = true
        shots += 1
        Task {
            if let data = await camera.capture() { await onPhoto(data) }
            isCapturing = false
        }
    }
}

private struct SideLabel: View {
    let title: String
    let glyph: PixelGlyph

    nonisolated init(title: String, glyph: PixelGlyph) {
        self.title = title
        self.glyph = glyph
    }

    var body: some View {
        VStack(spacing: 8) {
            PixelIcon(glyph).frame(height: 24)
            Text(title).font(.footnote).multilineTextAlignment(.center)
        }
        .foregroundStyle(Color.labelPaper)
        .frame(maxWidth: .infinity, minHeight: 60)
        .contentShape(.rect)
    }
}

/// 네 귀퉁이만 남긴 도트 테두리.
nonisolated private struct LabelCorners: Shape {
    func path(in r: CGRect) -> Path {
        let long: CGFloat = 32, thick: CGFloat = 4
        var path = Path()
        for x in [r.minX, r.maxX - long] { for y in [r.minY, r.maxY - thick] { path.addRect(CGRect(x: x, y: y, width: long, height: thick)) } }
        for x in [r.minX, r.maxX - thick] {
            path.addRect(CGRect(x: x, y: r.minY + thick, width: thick, height: long - thick))
            path.addRect(CGRect(x: x, y: r.maxY - long, width: thick, height: long - thick))
        }
        return path
    }
}

/// AVCaptureSession 감싸기. 세션 작업은 전부 queue에서만 한다.
nonisolated final class Camera: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "io.github.phantom9586.sulkkoji.camera")
    private let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
    /// 켜지는 사이 화면이 닫혔는지.
    private var isStopped = false
    private var pending: CheckedContinuation<Data?, Never>?

    var hasTorch: Bool { device?.hasTorch ?? false }

    func start() async -> CameraView.CameraState {
        guard let device else { return .missing }
        queue.async { [self] in isStopped = false }
        guard await AVCaptureDevice.requestAccess(for: .video) else { return .denied }
        return await withCheckedContinuation { continuation in
            queue.async { [self] in
                if session.inputs.isEmpty {
                    session.beginConfiguration()
                    session.sessionPreset = .photo
                    if let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input), session.canAddOutput(output) {
                        session.addInput(input)
                        session.addOutput(output)
                        output.connection(with: .video)?.videoRotationAngle = 90
                    }
                    session.commitConfiguration()
                }
                guard !session.inputs.isEmpty else { return continuation.resume(returning: .missing) }
                guard !isStopped else { return continuation.resume(returning: .starting) }
                session.startRunning()
                continuation.resume(returning: .ready)
            }
        }
    }

    func stop() {
        queue.async { [self] in
            isStopped = true
            session.stopRunning()
            finish(nil)
        }
    }

    func capture() async -> Data? {
        await withCheckedContinuation { continuation in
            queue.async { [self] in
                guard session.isRunning, pending == nil, output.connection(with: .video)?.isActive == true else { return continuation.resume(returning: nil) }
                pending = continuation
                output.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
            }
        }
    }

    func setTorch(_ on: Bool) {
        configure { device in
            let mode: AVCaptureDevice.TorchMode = on ? .on : .off
            if device.isTorchAvailable, device.isTorchModeSupported(mode) { device.torchMode = mode }
        }
    }

    func focus(at point: CGPoint) {
        configure { device in
            if device.isFocusPointOfInterestSupported, device.isFocusModeSupported(.autoFocus) {
                device.focusPointOfInterest = point
                device.focusMode = .autoFocus
            }
            if device.isExposurePointOfInterestSupported, device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposurePointOfInterest = point
                device.exposureMode = .continuousAutoExposure
            }
        }
    }

    private func configure(_ change: @escaping @Sendable (AVCaptureDevice) -> Void) {
        queue.async { [self] in
            guard let device, (try? device.lockForConfiguration()) != nil else { return }
            change(device)
            device.unlockForConfiguration()
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: (any Error)?) {
        let data = error == nil ? photo.fileDataRepresentation() : nil
        queue.async { [self] in finish(data) }
    }

    /// 사진 없이 촬영이 끝나도 불린다. 사진을 이미 넘겼으면 아무 일도 하지 않는다.
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor settings: AVCaptureResolvedPhotoSettings, error: (any Error)?) {
        queue.async { [self] in finish(nil) }
    }

    private func finish(_ data: Data?) {
        pending?.resume(returning: data)
        pending = nil
    }
}

private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    let onTap: (CGPoint) -> Void

    final class PreviewView: UIView {
        var onTap: ((CGPoint) -> Void)?
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }

        @objc func tapped(_ tap: UITapGestureRecognizer) {
            onTap?(preview.captureDevicePointConverted(fromLayerPoint: tap.location(in: self)))
        }
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.preview.session = session
        view.preview.videoGravity = .resizeAspectFill
        view.onTap = onTap
        view.addGestureRecognizer(UITapGestureRecognizer(target: view, action: #selector(PreviewView.tapped)))
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {}
}
