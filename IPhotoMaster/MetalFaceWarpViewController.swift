//
//  MetalFaceWarpViewController.swift
//  Gelişmiş Metal Shader Tabanlı Yüz Düzenleme
//

import UIKit
import MetalKit
import Vision
import ImageIO
import simd
import SnapKit

// MARK: - Pinch Structure
struct Pinch {
    var center: SIMD2<Float>  // 0..1 UV coordinates
    var radius: Float         // e.g. 0.10
    var strength: Float       // e.g. 0.15 (inward); -0.15 (outward)
    var pad: Float = 0
}

struct Uniforms {
    var pinchCount: UInt32 = 0
    var _pad: SIMD2<Float> = .zero
    var pinches: (Pinch,Pinch,Pinch,Pinch,Pinch,Pinch,Pinch,Pinch) =
        (Pinch(center:.zero, radius:0, strength:0, pad:0),
         Pinch(center:.zero, radius:0, strength:0, pad:0),
         Pinch(center:.zero, radius:0, strength:0, pad:0),
         Pinch(center:.zero, radius:0, strength:0, pad:0),
         Pinch(center:.zero, radius:0, strength:0, pad:0),
         Pinch(center:.zero, radius:0, strength:0, pad:0),
         Pinch(center:.zero, radius:0, strength:0, pad:0),
         Pinch(center:.zero, radius:0, strength:0, pad:0))
}

// MARK: - Face Warp Renderer
final class FaceWarpRenderer: NSObject, MTKViewDelegate {
    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private var pipeline: MTLRenderPipelineState!
    private var vertexBuffer: MTLBuffer!
    private var uniformBuffer: MTLBuffer!
    private var texture: MTLTexture!
    private var sampler: MTLSamplerState!

    var uniforms = Uniforms()

    init?(mtkView: MTKView, image: UIImage) {
        guard let dev = MTLCreateSystemDefaultDevice(),
              let cq = dev.makeCommandQueue()
        else {
            print("Metal device oluşturulamadı")
            return nil
    }
        self.device = dev
        self.commandQueue = cq
        super.init()

        mtkView.device = dev
        mtkView.colorPixelFormat = .bgra8Unorm
        mtkView.framebufferOnly = false
        mtkView.delegate = self

        // Setup pipeline with error handling
        if !setupPipeline(mtkView: mtkView, image: image) {
            print("Metal pipeline setup başarısız")
            return nil
        }
    }

    private func setupPipeline(mtkView: MTKView, image: UIImage) -> Bool {
        // Metal shader source - tam warp implementasyonu
        let shaderSource = """
        #include <metal_stdlib>
        using namespace metal;

        struct VertexIn {
            float2 position [[attribute(0)]];
            float2 texCoord [[attribute(1)]];
        };

        struct VertexOut {
            float4 position [[position]];
            float2 texCoord;
        };

        struct Pinch {
            float2 center;
            float  radius;
            float  strength;
            float  pad;
        };

        struct Uniforms {
            uint   pinchCount;
            float2 _pad;
            Pinch  pinches[8];
        };

        vertex VertexOut passthroughVertex(uint vid [[vertex_id]],
                                           const device VertexIn* verts [[buffer(0)]]) {
            VertexOut out;
            out.position = float4(verts[vid].position, 0.0, 1.0);
            out.texCoord = verts[vid].texCoord;
            return out;
        }

        inline float2 pinchDisplacement(float2 uv, float2 c, float radius, float strength) {
            float2 d = c - uv;
            float  r = length(d);
            if (r > radius || radius <= 0.0) return float2(0.0);
            float t = 1.0 - (r / radius);
            float falloff = t * t * (3.0 - 2.0 * t);
            float2 disp = normalize(d) * strength * falloff * r;
            return disp;
        }

        fragment float4 warpFragment(VertexOut in                [[stage_in]],
                                     constant Uniforms& uni      [[buffer(0)]],
                                     texture2d<float> baseTex    [[texture(0)]],
                                     sampler s                   [[sampler(0)]]) {
            float2 uv = in.texCoord;

            float2 total = float2(0.0);
            uint count = min(uni.pinchCount, (uint)8);
            for (uint i = 0; i < count; ++i) {
                total += pinchDisplacement(uv, uni.pinches[i].center,
                                           uni.pinches[i].radius,
                                           uni.pinches[i].strength);
            }

            float2 warpedUV = uv + total;
            warpedUV = clamp(warpedUV, float2(0.0), float2(1.0));

            return baseTex.sample(s, warpedUV);
        }
        """

        do {
            let lib = try device.makeLibrary(source: shaderSource, options: nil)
            guard let vertexFunc = lib.makeFunction(name: "passthroughVertex"),
                  let fragmentFunc = lib.makeFunction(name: "warpFragment") else {
                print("Shader fonksiyonları bulunamadı")
                return false
            }
            
            let desc = MTLRenderPipelineDescriptor()
            desc.vertexFunction = vertexFunc
            desc.fragmentFunction = fragmentFunc
            desc.colorAttachments[0].pixelFormat = mtkView.colorPixelFormat
            
            self.pipeline = try device.makeRenderPipelineState(descriptor: desc)
        } catch {
            print("Metal pipeline hatası: \(error)")
            return false
        }

        // Create texture and sampler first (need texture size for aspect-fit geometry)
        guard let texture = Self.makeTexture(from: image, device: device),
              let sampler = Self.makeSampler(device: device) else {
            print("Texture veya sampler oluşturulamadı")
            return false
        }
        self.texture = texture
        self.sampler = sampler

        // Setup vertex buffer with aspect-fit quad (letterboxing where needed)
        struct V { var pos: SIMD2<Float>; var uv: SIMD2<Float> }
        let viewW = max(mtkView.bounds.width, 1)
        let viewH = max(mtkView.bounds.height, 1)
        let viewAspect = Float(viewW / viewH)
        let texAspect = Float(texture.width) / Float(texture.height)
        var sx: Float = 1.0
        var sy: Float = 1.0
        if texAspect > viewAspect {
            // Image is wider than view: fit width, reduce height
            sy = viewAspect / texAspect
        } else {
            // Image is taller than view: fit height, reduce width
            sx = texAspect / viewAspect
        }

        let verts: [V] = [
            V(pos: [-sx, -sy], uv: [0, 1]),
            V(pos: [ sx, -sy], uv: [1, 1]),
            V(pos: [-sx,  sy], uv: [0, 0]),
            V(pos: [ sx,  sy], uv: [1, 0]),
        ]

        guard let vertexBuffer = device.makeBuffer(bytes: verts,
                                                   length: MemoryLayout<V>.stride * verts.count,
                                                   options: .storageModeShared) else {
            print("Vertex buffer oluşturulamadı")
            return false
        }
        self.vertexBuffer = vertexBuffer

        // Setup uniform buffer
        guard let uniformBuffer = device.makeBuffer(length: MemoryLayout<Uniforms>.stride,
                                                    options: .storageModeShared) else {
            print("Uniform buffer oluşturulamadı")
            return false
        }
        self.uniformBuffer = uniformBuffer

        return true
    }

    func updatePinches(_ pinches: [Pinch]) {
        var u = uniforms
        let clamped = Array(pinches.prefix(8))
        u.pinchCount = UInt32(clamped.count)
        
        var tuple: [Pinch] = Array(repeating: Pinch(center: .zero, radius: 0, strength: 0), count: 8)
        for i in 0..<clamped.count { tuple[i] = clamped[i] }
        u.pinches = (tuple[0], tuple[1], tuple[2], tuple[3], tuple[4], tuple[5], tuple[6], tuple[7])

        uniforms = u
    }

    func draw(in view: MTKView) {
        guard let drawable = view.currentDrawable,
              let rpd = view.currentRenderPassDescriptor,
              let cmd = commandQueue.makeCommandBuffer(),
              let enc = cmd.makeRenderCommandEncoder(descriptor: rpd),
              let pipeline = self.pipeline,
              let vertexBuffer = self.vertexBuffer,
              let uniformBuffer = self.uniformBuffer,
              let texture = self.texture,
              let sampler = self.sampler
        else {
            print("Metal draw: Gerekli kaynaklar hazır değil")
            return
        }

        // Update uniforms
        let ptr = uniformBuffer.contents()
        ptr.copyMemory(from: &uniforms, byteCount: MemoryLayout<Uniforms>.stride)

        enc.setRenderPipelineState(pipeline)
        enc.setVertexBuffer(vertexBuffer, offset: 0, index: 0)
        enc.setFragmentBuffer(uniformBuffer, offset: 0, index: 0)
        enc.setFragmentTexture(texture, index: 0)
        enc.setFragmentSamplerState(sampler, index: 0)
        enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        enc.endEncoding()
        cmd.present(drawable)
        cmd.commit()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        // Rebuild aspect-fit geometry when view size changes
        guard let texture = self.texture else { return }
        struct V { var pos: SIMD2<Float>; var uv: SIMD2<Float> }
        let viewW = max(size.width, 1)
        let viewH = max(size.height, 1)
        let viewAspect = Float(viewW / viewH)
        let texAspect = Float(texture.width) / Float(texture.height)
        var sx: Float = 1.0
        var sy: Float = 1.0
        if texAspect > viewAspect {
            sy = viewAspect / texAspect
        } else {
            sx = texAspect / viewAspect
        }
        let verts: [V] = [
            V(pos: [-sx, -sy], uv: [0, 1]),
            V(pos: [ sx, -sy], uv: [1, 1]),
            V(pos: [-sx,  sy], uv: [0, 0]),
            V(pos: [ sx,  sy], uv: [1, 0]),
        ]
        if let buf = device.makeBuffer(bytes: verts,
                                       length: MemoryLayout<V>.stride * verts.count,
                                       options: .storageModeShared) {
            self.vertexBuffer = buf
        }
    }

    // MARK: - Helper Methods
    private static func makeSampler(device: MTLDevice) -> MTLSamplerState? {
        let sd = MTLSamplerDescriptor()
        sd.minFilter = .linear
        sd.magFilter = .linear
        sd.mipFilter = .notMipmapped
        sd.sAddressMode = .clampToEdge
        sd.tAddressMode = .clampToEdge
        return device.makeSamplerState(descriptor: sd)
    }

    private static func makeTexture(from image: UIImage, device: MTLDevice) -> MTLTexture? {
        guard let cg = image.cgImage else { return nil }
        let width = cg.width, height = cg.height

        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm,
                                                            width: width, height: height,
                                                            mipmapped: false)
        desc.usage = [.shaderRead]
        guard let tex = device.makeTexture(descriptor: desc) else { return nil }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        var raw = [UInt8](repeating: 0, count: width*height*4)
        let ctx = CGContext(data: &raw, width: width, height: height, bitsPerComponent: 8,
                            bytesPerRow: width*4, space: colorSpace,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))

        tex.replace(region: MTLRegionMake2D(0, 0, width, height),
                    mipmapLevel: 0,
                    withBytes: raw, bytesPerRow: width*4)
        return tex
    }
}

// MARK: - Metal Face Warp View Controller
final class MetalFaceWarpViewController: UIViewController {
    
    private var mtkView: MTKView!
    private var renderer: FaceWarpRenderer!
    private var originalImage: UIImage?
    
    // Pending image property - viewDidLoad'dan önce set edilir
    var pendingImage: UIImage?
    
    // UI Elements
    private let toolsScrollView = UIScrollView()
    private let toolsStackView = UIStackView()
    private let sliderContainerView = UIView()
    private let intensitySlider = UISlider()
    private let intensityLabel = UILabel()
    private let applyButton = UIButton()
    private let cancelButton = UIButton()
    private let resetButton = UIButton()
    
    // Yüz tespit durum label'ı
    private let faceDetectionStatusLabel = UILabel()
    
    // Face editing properties
    private var selectedTool: FaceWarpTool?
    private var currentPinches: [Pinch] = []
    private var basePinches: [Pinch] = []
    var onImageProcessed: ((UIImage) -> Void)?
    
    enum FaceWarpTool: CaseIterable {
        case jawline, faceSlimming, lipEnhancement, noseSlimming, eyeEnlargement
        
        var name: String {
            switch self {
            case .jawline: return "Jawline"
            case .faceSlimming: return "Yüz İncelme"
            case .lipEnhancement: return "Dudak"
            case .noseSlimming: return "Burun"
            case .eyeEnlargement: return "Göz"
            }
        }
        
        var icon: String {
            switch self {
            case .jawline: return "face.dashed"
            case .faceSlimming: return "arrow.left.and.right"
            case .lipEnhancement: return "mouth"
            case .noseSlimming: return "nose"
            case .eyeEnlargement: return "eye"
            }
        }
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setupMTKView()
        setupTools()
        setupFaceDetectionIndicator()
        
        // Configure with pending image if available
        if let image = pendingImage {
            configure(with: image)
        }
    }
    
    private func setupUI() {
        view.backgroundColor = UIColor.black.withAlphaComponent(0.9)
        
        // Background blur
        let blurEffect = UIBlurEffect(style: .systemMaterialDark)
        let blurView = UIVisualEffectView(effect: blurEffect)
        view.addSubview(blurView)
        blurView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }
    
    private func setupFaceDetectionIndicator() {
        faceDetectionStatusLabel.text = "⚠️ Yüz Bekleniyor"
        faceDetectionStatusLabel.textColor = .systemOrange
        faceDetectionStatusLabel.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        faceDetectionStatusLabel.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        faceDetectionStatusLabel.layer.cornerRadius = 8
        faceDetectionStatusLabel.clipsToBounds = true
        faceDetectionStatusLabel.textAlignment = .center
        view.addSubview(faceDetectionStatusLabel)
        
        faceDetectionStatusLabel.snp.makeConstraints { make in
            make.top.equalTo(mtkView.snp.top).offset(10)
            make.trailing.equalTo(mtkView.snp.trailing).inset(10)
            make.width.equalTo(120)
            make.height.equalTo(25)
        }
    }
    
    private func setupMTKView() {
        mtkView = MTKView()
        mtkView.layer.cornerRadius = 12
        mtkView.clipsToBounds = true
        mtkView.enableSetNeedsDisplay = true // Değiştirildi: false -> true
        mtkView.isPaused = false
        mtkView.preferredFramesPerSecond = 30 // Değiştirildi: 60 -> 30
        view.addSubview(mtkView)
        
        mtkView.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(20)
            make.leading.trailing.equalToSuperview().inset(20)
            make.height.equalTo(350)
        }
    }
    
    private func setupTools() {
        // Tools scroll view
        toolsScrollView.showsHorizontalScrollIndicator = false
        toolsScrollView.alwaysBounceHorizontal = true
        view.addSubview(toolsScrollView)
        
        toolsStackView.axis = .horizontal
        toolsStackView.spacing = 15
        toolsStackView.alignment = .center
        toolsScrollView.addSubview(toolsStackView)
        
        // Create tool buttons
        for tool in FaceWarpTool.allCases {
            let toolView = createToolView(for: tool)
            toolsStackView.addArrangedSubview(toolView)
        }
        
        // Slider container
        sliderContainerView.backgroundColor = UIColor.systemGray6.withAlphaComponent(0.9)
        sliderContainerView.layer.cornerRadius = 20
        view.addSubview(sliderContainerView)
        
        // Intensity controls
        intensityLabel.text = "Yoğunluk: 0%"
        intensityLabel.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        intensityLabel.textColor = .label
        intensityLabel.textAlignment = .center
        sliderContainerView.addSubview(intensityLabel)
        
        intensitySlider.minimumValue = 0.0
        intensitySlider.maximumValue = 1.0
        intensitySlider.value = 0.0
        intensitySlider.isEnabled = false
        intensitySlider.addTarget(self, action: #selector(sliderValueChanged), for: .valueChanged)
        sliderContainerView.addSubview(intensitySlider)
        
        // Action buttons
        setupActionButtons()
        setupConstraints()
    }
    
    private func createToolView(for tool: FaceWarpTool) -> UIView {
        let containerView = UIView()
        containerView.backgroundColor = UIColor.systemGray5.withAlphaComponent(0.8)
        containerView.layer.cornerRadius = 15
        containerView.layer.borderWidth = 2
        containerView.layer.borderColor = UIColor.clear.cgColor
        
        let iconView = UIImageView()
        iconView.image = UIImage(systemName: tool.icon)
        iconView.tintColor = UIColor(red: 1.0, green: 0.4, blue: 0.3, alpha: 0.8)
        iconView.contentMode = .scaleAspectFit
        
        let nameLabel = UILabel()
        nameLabel.text = tool.name
        nameLabel.font = UIFont.systemFont(ofSize: 10, weight: .medium)
        nameLabel.textColor = .label
        nameLabel.textAlignment = .center
        nameLabel.numberOfLines = 2
        
        containerView.addSubview(iconView)
        containerView.addSubview(nameLabel)
        
        // Layout
        containerView.snp.makeConstraints { make in
            make.width.equalTo(75)
            make.height.equalTo(75)
        }
        
        iconView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(8)
            make.centerX.equalToSuperview()
            make.size.equalTo(22)
        }
        
        nameLabel.snp.makeConstraints { make in
            make.top.equalTo(iconView.snp.bottom).offset(4)
            make.leading.trailing.equalToSuperview().inset(4)
            make.bottom.equalToSuperview().inset(4)
        }
        
        // Tap gesture
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(toolTapped(_:)))
        containerView.addGestureRecognizer(tapGesture)
        containerView.tag = FaceWarpTool.allCases.firstIndex(of: tool) ?? 0
        
        return containerView
    }
    
    private func setupActionButtons() {
        cancelButton.setTitle("İptal", for: .normal)
        cancelButton.setTitleColor(.systemRed, for: .normal)
        cancelButton.backgroundColor = UIColor.systemGray6.withAlphaComponent(0.9)
        cancelButton.layer.cornerRadius = 12
        cancelButton.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)
        
        resetButton.setTitle("Sıfırla", for: .normal)
        resetButton.setTitleColor(.systemOrange, for: .normal)
        resetButton.backgroundColor = UIColor.systemGray6.withAlphaComponent(0.9)
        resetButton.layer.cornerRadius = 12
        resetButton.addTarget(self, action: #selector(resetTapped), for: .touchUpInside)
        
        applyButton.setTitle("Uygula", for: .normal)
        applyButton.setTitleColor(.white, for: .normal)
        applyButton.backgroundColor = .systemBlue
        applyButton.layer.cornerRadius = 12
        applyButton.addTarget(self, action: #selector(applyTapped), for: .touchUpInside)
        
        view.addSubview(cancelButton)
        view.addSubview(resetButton)
        view.addSubview(applyButton)
    }
    
    private func setupConstraints() {
        toolsScrollView.snp.makeConstraints { make in
            make.top.equalTo(mtkView.snp.bottom).offset(20)
            make.leading.trailing.equalToSuperview()
            make.height.equalTo(95)
        }
        
        toolsStackView.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(UIEdgeInsets(top: 10, left: 20, bottom: 10, right: 20))
            make.height.equalTo(75)
        }
        
        sliderContainerView.snp.makeConstraints { make in
            make.top.equalTo(toolsScrollView.snp.bottom).offset(20)
            make.leading.trailing.equalToSuperview().inset(20)
            make.height.equalTo(80)
        }
        
        intensityLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(12)
            make.centerX.equalToSuperview()
        }
        
        intensitySlider.snp.makeConstraints { make in
            make.top.equalTo(intensityLabel.snp.bottom).offset(8)
            make.leading.trailing.equalToSuperview().inset(20)
            make.bottom.equalToSuperview().inset(12)
        }
        
        cancelButton.snp.makeConstraints { make in
            make.bottom.equalTo(view.safeAreaLayoutGuide).inset(20)
            make.leading.equalToSuperview().offset(20)
            make.width.equalTo(80)
            make.height.equalTo(50)
        }
        
        resetButton.snp.makeConstraints { make in
            make.bottom.equalTo(view.safeAreaLayoutGuide).inset(20)
            make.centerX.equalToSuperview()
            make.width.equalTo(80)
            make.height.equalTo(50)
        }
        
        applyButton.snp.makeConstraints { make in
            make.bottom.equalTo(view.safeAreaLayoutGuide).inset(20)
            make.trailing.equalToSuperview().inset(20)
            make.width.equalTo(80)
            make.height.equalTo(50)
        }
    }
    
    // MARK: - Actions
    @objc private func toolTapped(_ sender: UITapGestureRecognizer) {
        guard let containerView = sender.view else { return }
        
        // Yüz tespit kontrolü
        guard !basePinches.isEmpty else {
            let alert = UIAlertController(
                title: "Uyarı",
                message: "Önce bir fotoğraf yükleyip yüz tespiti yapılmalı",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "Tamam", style: .default))
            present(alert, animated: true)
            return
        }
        
        let toolIndex = containerView.tag
        
        // Reset all tool views
        for case let toolView in toolsStackView.arrangedSubviews {
            toolView.layer.borderColor = UIColor.clear.cgColor
            toolView.transform = CGAffineTransform.identity
        }
        
        // Highlight selected
        containerView.layer.borderColor = UIColor.systemBlue.cgColor
        UIView.animate(withDuration: 0.2) {
            containerView.transform = CGAffineTransform(scaleX: 1.1, y: 1.1)
        }
        
        selectedTool = FaceWarpTool.allCases[toolIndex]
        intensitySlider.isEnabled = true
        intensitySlider.value = 0.0
        intensityLabel.text = "Yoğunluk: 0%"
        
        print("Tool seçildi: \(selectedTool?.name ?? "Unknown")")
    }
    
    @objc private func sliderValueChanged() {
        guard !basePinches.isEmpty else {
            print("⚠️ Henüz yüz tespit edilmedi!")
            intensitySlider.value = 0
            return
        }
        
        let intensity = intensitySlider.value
        intensityLabel.text = "Yoğunluk: \(Int(intensity * 100))%"
        
        guard let tool = selectedTool else { return }
        
        print("Slider değeri: \(intensity), Tool: \(tool.name)")
        
        // Update pinches
        let updatedPinches = applyToolIntensity(tool: tool, intensity: intensity)
        
        // Renderer'a gönder
        renderer?.updatePinches(updatedPinches)
        
        // Force immediate render
        mtkView.setNeedsDisplay()
    }
    
    @objc private func resetTapped() {
        intensitySlider.value = 0.0
        intensityLabel.text = "Yoğunluk: 0%"
        selectedTool = nil
        intensitySlider.isEnabled = false
        
        // Reset tool views
        for case let toolView in toolsStackView.arrangedSubviews {
            toolView.layer.borderColor = UIColor.clear.cgColor
            toolView.transform = CGAffineTransform.identity
        }
        
        // Reset pinches
        renderer?.updatePinches([])
    }
    
    @objc private func applyTapped() {
        // Capture rendered result
        if let image = captureRenderedImage() {
            onImageProcessed?(image)
        }
        dismiss(animated: true)
    }
    
    @objc private func cancelTapped() {
        dismiss(animated: true)
    }
    
    // MARK: - Face Detection and Setup
    func configure(with image: UIImage) {
        originalImage = image
        
        // Durum güncelle
        DispatchQueue.main.async {
            self.faceDetectionStatusLabel.text = "🔄 Yüz Aranıyor"
            self.faceDetectionStatusLabel.textColor = .systemYellow
        }
        
        // Ensure layout is applied so mtkView has correct bounds/aspect
        self.view.layoutIfNeeded()
        guard let newRenderer = FaceWarpRenderer(mtkView: mtkView, image: image) else {
            print("❌ Renderer oluşturulamadı")
            self.faceDetectionStatusLabel.text = "❌ Hata"
            self.faceDetectionStatusLabel.textColor = .systemRed
            return
        }
        renderer = newRenderer
        
        detectLandmarks(on: image) { [weak self] pinches in
            guard let self = self else { return }
            self.basePinches = pinches
            
            print("✅ Configure tamamlandı. Pinch sayısı: \(pinches.count)")
            
            // Durum güncelle
            DispatchQueue.main.async {
                if pinches.isEmpty {
                    self.faceDetectionStatusLabel.text = "❌ Yüz Bulunamadı"
                    self.faceDetectionStatusLabel.textColor = .systemRed
                } else {
                    self.faceDetectionStatusLabel.text = "✅ Yüz Tespit Edildi"
                    self.faceDetectionStatusLabel.textColor = .systemGreen
                    
                    // Debug için yüz bölgelerini göster
                    self.debugFaceRegions()
                }
            }
            
            self.renderer?.updatePinches([])
        }
    }
    
    private func debugFaceRegions() {
        // Önceki debug view'ları temizle
        mtkView.subviews.forEach { $0.removeFromSuperview() }
        
        // Her pinch noktası için marker ekle (aspect-fit içerik rect'i ile)
        for (index, pinch) in basePinches.enumerated() {
            let markerSize: CGFloat = 10
            let marker = UIView(frame: CGRect(x: 0, y: 0, width: markerSize, height: markerSize))
            
            // Her bölge için farklı renk
            switch index {
            case 0: marker.backgroundColor = .red      // Burun
            case 1,2: marker.backgroundColor = .blue   // Yanaklar
            case 3: marker.backgroundColor = .green    // Çene
            case 4: marker.backgroundColor = .purple   // Dudak
            case 5,6: marker.backgroundColor = .orange // Gözler
            default: marker.backgroundColor = .yellow
            }
            
            marker.layer.cornerRadius = markerSize/2
            marker.alpha = 0.7
            
            // MTKView içindeki aspect-fit içerik rect'i
            let contentRect = self.currentContentRect()
            let x = contentRect.origin.x + CGFloat(pinch.center.x) * contentRect.width
            let y = contentRect.origin.y + CGFloat(pinch.center.y) * contentRect.height
            marker.center = CGPoint(x: x, y: y)
            mtkView.addSubview(marker)
            
            // Label ekle
            let label = UILabel()
            label.text = String(index)
            label.textColor = .white
            label.font = UIFont.systemFont(ofSize: 10, weight: .bold)
            label.sizeToFit()
            label.center = CGPoint(x: x, y: y - 15)
            mtkView.addSubview(label)
        }
    }
    
    private func detectLandmarks(on image: UIImage, completion: @escaping ([Pinch]) -> Void) {
        guard let cg = image.cgImage else {
            print("CGImage oluşturulamadı")
            completion([])
            return
        }
        
        let req = VNDetectFaceLandmarksRequest { [weak self] req, error in
            if let error = error {
                print("Vision hatası: \(error)")
                DispatchQueue.main.async { completion([]) }
                return
            }
            
            guard let obs = (req.results as? [VNFaceObservation])?.first,
                  let landmarks = obs.landmarks else {
                print("Yüz landmark'ları bulunamadı")
                DispatchQueue.main.async { completion([]) }
                return
            }
            
            let size = CGSize(width: cg.width, height: cg.height)
            let pinches = self?.buildBasePinches(from: obs, landmarks: landmarks, imageSize: size) ?? []
            print("Oluşturulan pinch sayısı: \(pinches.count)")
            
            DispatchQueue.main.async {
                completion(pinches)
            }
        }
        
        req.revision = VNDetectFaceLandmarksRequestRevision3
        
        // Use correct image orientation
        let cgOri = self.cgImageOrientation(from: image.imageOrientation)
        let handler = VNImageRequestHandler(cgImage: cg, orientation: cgOri, options: [:])
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try handler.perform([req])
            } catch {
                print("Vision request hatası: \(error)")
                DispatchQueue.main.async { completion([]) }
            }
        }
    }
    
    private func buildBasePinches(from face: VNFaceObservation,
                                  landmarks: VNFaceLandmarks2D,
                                  imageSize: CGSize) -> [Pinch] {
        var pinches: [Pinch] = []
        
        // 0: Nose tip pinch - burun küçültme
        if let nose = landmarks.nose?.normalizedPoints, !nose.isEmpty {
            let noseTipRel = avg(nose.map { CGPoint(x: Double($0.x), y: Double($0.y)) })
            let noseTipImg = imagePoint(from: noseTipRel, face: face, imageSize: imageSize)
            let noseUV = norm(noseTipImg, imageSize: imageSize)
            
            pinches.append(Pinch(center: noseUV, radius: 0.06, strength: 0.0))
            print("Index 0 - Burun pinch eklendi: \(noseUV)")
        }
        
        // 1,2: Cheek pinches - yanak inceltme (sol, sağ)
        if let contour = landmarks.faceContour?.normalizedPoints, contour.count >= 17 {
            let li = min(4, contour.count - 1)
            let ri = max(contour.count - 5, 0)
            
            let leftRel  = CGPoint(x: Double(contour[li].x), y: Double(contour[li].y))
            let rightRel = CGPoint(x: Double(contour[ri].x), y: Double(contour[ri].y))
            let leftImg  = imagePoint(from: leftRel, face: face, imageSize: imageSize)
            let rightImg = imagePoint(from: rightRel, face: face, imageSize: imageSize)
            
            let leftUV  = norm(leftImg, imageSize: imageSize)
            let rightUV = norm(rightImg, imageSize: imageSize)
            
            pinches.append(Pinch(center: leftUV,  radius: 0.12, strength: 0.0))  // Index 1
            pinches.append(Pinch(center: rightUV, radius: 0.12, strength: 0.0)) // Index 2
            print("Index 1,2 - Yanak pinch'leri eklendi: \(leftUV), \(rightUV)")
        }
        
        // 3: Jawline pinch - çene ortası
        if let contour = landmarks.faceContour?.normalizedPoints, contour.count > 10 {
            let chinIndex = contour.count / 2
            let chinRel = CGPoint(x: Double(contour[chinIndex].x), y: Double(contour[chinIndex].y))
            let chinImg = imagePoint(from: chinRel, face: face, imageSize: imageSize)
            let chinUV = norm(chinImg, imageSize: imageSize)
            
            pinches.append(Pinch(center: chinUV, radius: 0.08, strength: 0.0)) // Index 3
            print("Index 3 - Çene pinch eklendi: \(chinUV)")
        }
        
        // 4: Lip enhancement - dudak merkezi
        if let outerLips = landmarks.outerLips?.normalizedPoints, !outerLips.isEmpty {
            let lipCenter = avg(outerLips.map { CGPoint(x: Double($0.x), y: Double($0.y)) })
            let lipImg = imagePoint(from: lipCenter, face: face, imageSize: imageSize)
            let lipUV = norm(lipImg, imageSize: imageSize)
            
            pinches.append(Pinch(center: lipUV, radius: 0.05, strength: 0.0)) // Index 4
            print("Index 4 - Dudak pinch eklendi: \(lipUV)")
        }
        
        // 5,6: Eye enhancement - sol ve sağ göz
        if let leftEye = landmarks.leftEye?.normalizedPoints, !leftEye.isEmpty {
            let eyeCenter = avg(leftEye.map { CGPoint(x: Double($0.x), y: Double($0.y)) })
            let eyeImg = imagePoint(from: eyeCenter, face: face, imageSize: imageSize)
            let eyeUV = norm(eyeImg, imageSize: imageSize)
            
            pinches.append(Pinch(center: eyeUV, radius: 0.04, strength: 0.0)) // Index 5
            print("Index 5 - Sol göz pinch eklendi: \(eyeUV)")
        }
        
        if let rightEye = landmarks.rightEye?.normalizedPoints, !rightEye.isEmpty {
            let eyeCenter = avg(rightEye.map { CGPoint(x: Double($0.x), y: Double($0.y)) })
            let eyeImg = imagePoint(from: eyeCenter, face: face, imageSize: imageSize)
            let eyeUV = norm(eyeImg, imageSize: imageSize)
            
            pinches.append(Pinch(center: eyeUV, radius: 0.04, strength: 0.0)) // Index 6
            print("Index 6 - Sağ göz pinch eklendi: \(eyeUV)")
        }
        
        print("Toplam oluşturulan pinch sayısı: \(pinches.count)")
        return pinches
    }
    
    private func applyToolIntensity(tool: FaceWarpTool, intensity: Float) -> [Pinch] {
        var updatedPinches = basePinches
        
        print("Tool: \(tool.name), Intensity: \(intensity), Base pinches: \(basePinches.count)")
        
        switch tool {
        case .noseSlimming:
            // Index 0: Burun
            if updatedPinches.count > 0 {
                updatedPinches[0].strength = intensity * 0.15  // Artırıldı
                print("Index 0 - Burun strength: \(updatedPinches[0].strength)")
            } else {
                print("Burun pinch bulunamadı")
            }
            
        case .faceSlimming:
            // Index 1,2: Sol ve sağ yanak
            if updatedPinches.count > 2 {
                updatedPinches[1].strength = intensity * 0.12  // Artırıldı
                updatedPinches[2].strength = intensity * 0.12  // Artırıldı
                print("Index 1,2 - Yanak strength: \(intensity * 0.12)")
            } else {
                print("Yanak pinch'leri bulunamadı - Array count: \(updatedPinches.count)")
            }
            
        case .jawline:
            // Index 3: Çene
            if updatedPinches.count > 3 {
                updatedPinches[3].strength = -intensity * 0.15  // Artırıldı
                print("Index 3 - Çene strength: \(-intensity * 0.15)")
            } else {
                print("Çene pinch bulunamadı")
            }
            
        case .lipEnhancement:
            // Index 4: Dudak
            if updatedPinches.count > 4 {
                updatedPinches[4].strength = -intensity * 0.10  // Artırıldı
                print("Index 4 - Dudak strength: \(-intensity * 0.10)")
            } else {
                print("Dudak pinch bulunamadı")
            }
            
        case .eyeEnlargement:
            // Index 5,6: Sol ve sağ göz
            if updatedPinches.count > 6 {
                updatedPinches[5].strength = -intensity * 0.08  // Artırıldı
                updatedPinches[6].strength = -intensity * 0.08  // Artırıldı
                print("Index 5,6 - Göz strength: \(-intensity * 0.08)")
            } else {
                print("Göz pinch'leri bulunamadı")
            }
        }
        
        // Active pinch'leri logla
        let activePinches = updatedPinches.filter { $0.strength != 0.0 }
        print("Aktif pinch sayısı: \(activePinches.count)")
        
        // Debug için renderer'a gönderilen değerleri logla
        print("📊 Renderer'a gönderiliyor:")
        for (index, pinch) in updatedPinches.enumerated() {
            if pinch.strength != 0 {
                print("  Index \(index): center=\(pinch.center), strength=\(pinch.strength)")
            }
        }
        
        return updatedPinches
    }
    
    private func captureRenderedImage() -> UIImage? {
        guard let mtkView = mtkView else {
            print("MTKView mevcut değil")
            return originalImage
        }
        
        // MTKView'dan direkt snapshot al (Metal texture yerine)
        let renderer = UIGraphicsImageRenderer(size: mtkView.bounds.size)
        let image = renderer.image { context in
            mtkView.layer.render(in: context.cgContext)
        }
        
        return image
    }
    
    // MARK: - Helper Methods
    private func norm(_ p: CGPoint, imageSize: CGSize) -> SIMD2<Float> {
        // Top-left origin to match vertex UVs and fragment sampling
        return SIMD2(Float(p.x / imageSize.width), Float(p.y / imageSize.height))
    }

    // MTKView içinde görüntünün gerçekten çizildiği rect (aspect-fit)
    private func currentContentRect() -> CGRect {
        let viewSize = mtkView.bounds.size
        let viewAspect = max(viewSize.width, 1) / max(viewSize.height, 1)
        let imgSize = originalImage?.size ?? .zero
        guard imgSize.width > 0, imgSize.height > 0 else { return mtkView.bounds }
        let texAspect = imgSize.width / imgSize.height
        var drawSize = CGSize(width: viewSize.width, height: viewSize.height)
        if texAspect > viewAspect {
            drawSize.height = viewSize.width / texAspect
        } else {
            drawSize.width = viewSize.height * texAspect
        }
        let origin = CGPoint(x: (viewSize.width - drawSize.width) * 0.5,
                             y: (viewSize.height - drawSize.height) * 0.5)
        return CGRect(origin: origin, size: drawSize)
    }

    // UIImage.Orientation -> CGImagePropertyOrientation
    private func cgImageOrientation(from uiOri: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch uiOri {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }
    
    private func imagePoint(from point: CGPoint, face: VNFaceObservation, imageSize: CGSize) -> CGPoint {
        let bb = face.boundingBox
        let x = bb.origin.x * imageSize.width + point.x * bb.size.width * imageSize.width
        let y = (1.0 - (bb.origin.y + point.y * bb.size.height)) * imageSize.height
        return CGPoint(x: x, y: y)
    }
    
    private func avg(_ pts: [CGPoint]) -> CGPoint {
        guard !pts.isEmpty else { return .zero }
        let sx = pts.reduce(0.0) { $0 + $1.x }
        let sy = pts.reduce(0.0) { $0 + $1.y }
        return CGPoint(x: sx / Double(pts.count), y: sy / Double(pts.count))
    }
}
