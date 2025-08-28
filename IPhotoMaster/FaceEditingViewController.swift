//
//  FaceEditingViewController.swift
//  AI Photo Master - Yüz Düzenleme Araçları
//

import UIKit
import Vision
import CoreImage
import SnapKit

struct FaceTool {
    let name: String
    let icon: String
    let type: FaceToolType
}

enum FaceToolType {
    case jawline
    case faceSlimming
    case lipEnhancement
    case noseSlimming
    case blemishRemoval
    case teethWhitening
    case skinSmoothing
    case eyeEnlargement
}

class FaceEditingViewController: UIViewController {
    
    // MARK: - UI Elements
    private let imageView = UIImageView()
    private let toolsScrollView = UIScrollView()
    private let toolsStackView = UIStackView()
    private let sliderContainerView = UIView()
    private let intensitySlider = UISlider()
    private let intensityLabel = UILabel()
    private let applyButton = UIButton()
    private let cancelButton = UIButton()
    private let resetButton = UIButton()
    
    // MARK: - Properties
    var originalImage: UIImage?
    var currentEditedImage: UIImage?
    var onImageProcessed: ((UIImage) -> Void)?
    
    private var selectedTool: FaceTool?
    private var faceObservations: [VNFaceObservation] = []
    private let ciContext = CIContext()
    
    // MARK: - Face Tools
    private let faceTools: [FaceTool] = [
        FaceTool(name: "Jawline", icon: "face.dashed", type: .jawline),
        FaceTool(name: "Yüz İncelme", icon: "arrow.left.and.right", type: .faceSlimming),
        FaceTool(name: "Dudak", icon: "mouth", type: .lipEnhancement),
        FaceTool(name: "Burun", icon: "nose", type: .noseSlimming),
        FaceTool(name: "Leke Giderme", icon: "bandage", type: .blemishRemoval),
        FaceTool(name: "Diş Beyazlatma", icon: "mouth.fill", type: .teethWhitening),
        FaceTool(name: "Cilt Düzeltme", icon: "sparkles", type: .skinSmoothing),
        FaceTool(name: "Göz Büyültme", icon: "eye", type: .eyeEnlargement)
    ]
    
    // MARK: - Lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setupTools()
        detectFaces()
    }
    
    // MARK: - UI Setup
    private func setupUI() {
        view.backgroundColor = UIColor.black.withAlphaComponent(0.9)
        
        // Background blur
        let blurEffect = UIBlurEffect(style: .systemMaterialDark)
        let blurView = UIVisualEffectView(effect: blurEffect)
        view.addSubview(blurView)
        blurView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        
        // Image view
        imageView.contentMode = .scaleAspectFit
        imageView.layer.cornerRadius = 12
        imageView.clipsToBounds = true
        view.addSubview(imageView)
        
        // Tools scroll view
        toolsScrollView.showsHorizontalScrollIndicator = false
        toolsScrollView.alwaysBounceHorizontal = true
        view.addSubview(toolsScrollView)
        
        toolsStackView.axis = .horizontal
        toolsStackView.spacing = 15
        toolsStackView.alignment = .center
        toolsScrollView.addSubview(toolsStackView)
        
        // Slider container
        sliderContainerView.backgroundColor = UIColor.systemGray6.withAlphaComponent(0.9)
        sliderContainerView.layer.cornerRadius = 20
        view.addSubview(sliderContainerView)
        
        // Intensity label
        intensityLabel.text = "Yoğunluk: 0%"
        intensityLabel.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        intensityLabel.textColor = .label
        intensityLabel.textAlignment = .center
        sliderContainerView.addSubview(intensityLabel)
        
        // Intensity slider
        intensitySlider.minimumValue = 0.0
        intensitySlider.maximumValue = 1.0
        intensitySlider.value = 0.0
        intensitySlider.isEnabled = false
        intensitySlider.addTarget(self, action: #selector(sliderValueChanged), for: .valueChanged)
        sliderContainerView.addSubview(intensitySlider)
        
        setupActionButtons()
        setupConstraints()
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
    
    private func setupTools() {
        for tool in faceTools {
            let toolView = createToolView(for: tool)
            toolsStackView.addArrangedSubview(toolView)
        }
    }
    
    private func createToolView(for tool: FaceTool) -> UIView {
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
        containerView.tag = faceTools.firstIndex(where: { $0.name == tool.name }) ?? 0
        
        return containerView
    }
    
    private func setupConstraints() {
        imageView.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(20)
            make.leading.trailing.equalToSuperview().inset(20)
            make.height.equalTo(300)
        }
        
        toolsScrollView.snp.makeConstraints { make in
            make.top.equalTo(imageView.snp.bottom).offset(20)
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
    
    // MARK: - Face Detection
    private func detectFaces() {
        guard let image = originalImage, let cgImage = image.cgImage else { return }
        
        let request = VNDetectFaceLandmarksRequest { [weak self] request, error in
            guard let observations = request.results as? [VNFaceObservation] else { return }
            
            DispatchQueue.main.async {
                self?.faceObservations = observations
                print("Yüz tespiti: \(observations.count) yüz bulundu")
            }
        }
        
        let handler = VNImageRequestHandler(cgImage: cgImage)
        try? handler.perform([request])
    }
    
    // MARK: - Actions
    @objc private func toolTapped(_ sender: UITapGestureRecognizer) {
        guard let containerView = sender.view else { return }
        let toolIndex = containerView.tag
        
        // Reset all tool views
        for case let toolView in toolsStackView.arrangedSubviews {
            toolView.layer.borderColor = UIColor.clear.cgColor
            toolView.transform = CGAffineTransform.identity
        }
        
        // Highlight selected tool
        containerView.layer.borderColor = UIColor.systemBlue.cgColor
        UIView.animate(withDuration: 0.2) {
            containerView.transform = CGAffineTransform(scaleX: 1.1, y: 1.1)
        }
        
        // Select tool and enable slider
        selectedTool = faceTools[toolIndex]
        intensitySlider.isEnabled = true
        intensitySlider.value = 0.0
        intensityLabel.text = "Yoğunluk: 0%"
        
        print("Araç seçildi: \(selectedTool?.name ?? "Unknown")")
    }
    
    @objc private func sliderValueChanged() {
        let intensity = intensitySlider.value
        intensityLabel.text = "Yoğunluk: \(Int(intensity * 100))%"
        
        guard let tool = selectedTool, let originalImage = originalImage else { return }
        
        // Apply face editing
        let processedImage = applyFaceEdit(to: originalImage, tool: tool, intensity: intensity)
        imageView.image = processedImage
    }
    
    @objc private func resetTapped() {
        guard let originalImage = originalImage else { return }
        
        imageView.image = originalImage
        intensitySlider.value = 0.0
        intensityLabel.text = "Yoğunluk: 0%"
        selectedTool = nil
        intensitySlider.isEnabled = false
        
        // Reset tool views
        for case let toolView in toolsStackView.arrangedSubviews {
            toolView.layer.borderColor = UIColor.clear.cgColor
            toolView.transform = CGAffineTransform.identity
        }
    }
    
    @objc private func applyTapped() {
        guard let processedImage = imageView.image else { return }
        onImageProcessed?(processedImage)
        dismiss(animated: true)
    }
    
    @objc private func cancelTapped() {
        dismiss(animated: true)
    }
    
    // MARK: - Face Editing Processing
    private func applyFaceEdit(to image: UIImage, tool: FaceTool, intensity: Float) -> UIImage {
        switch tool.type {
        case .jawline:
            return applyJawlineEdit(to: image, intensity: intensity)
        case .faceSlimming:
            return applyFaceSlimming(to: image, intensity: intensity)
        case .lipEnhancement:
            return applyLipEnhancement(to: image, intensity: intensity)
        case .noseSlimming:
            return applyNoseSlimming(to: image, intensity: intensity)
        case .eyeEnlargement:
            return applyEyeEnlargement(to: image, intensity: intensity)
        case .skinSmoothing:
            return applySkinSmoothing(to: image, intensity: intensity)
        case .blemishRemoval:
            return applyBlemishRemoval(to: image, intensity: intensity)
        case .teethWhitening:
            return applyTeethWhitening(to: image, intensity: intensity)
        }
    }
    
    // MARK: - Shape Tools (Improved)
    private func applyJawlineEdit(to image: UIImage, intensity: Float) -> UIImage {
        // Çok daha küçük radius ve hafif efekt
        let center = CGPoint(x: image.size.width * 0.5, y: image.size.height * 0.8)
        let radius = Float(min(image.size.width, image.size.height)) * 0.12 // Çok küçültüldü
        return applyBumpDistortion(to: image, center: center, radius: radius, scale: intensity * 0.15) // Çok hafif
    }
    
    private func applyFaceSlimming(to image: UIImage, intensity: Float) -> UIImage {
        // Yan taraflar için çok küçük pinch
        let leftCenter = CGPoint(x: image.size.width * 0.25, y: image.size.height * 0.5)
        let rightCenter = CGPoint(x: image.size.width * 0.75, y: image.size.height * 0.5)
        let radius = Float(min(image.size.width, image.size.height)) * 0.08 // Çok küçük
        let scale = 1.0 + intensity * 0.1 // Çok hafif
        
        var result = applyPinchDistortion(to: image, center: leftCenter, radius: radius, scale: scale)
        result = applyPinchDistortion(to: result, center: rightCenter, radius: radius, scale: scale)
        return result
    }
    
    private func applyLipEnhancement(to image: UIImage, intensity: Float) -> UIImage {
        // Sadece dudak bölgesi, çok küçük
        let center = CGPoint(x: image.size.width * 0.5, y: image.size.height * 0.68)
        let radius = Float(min(image.size.width, image.size.height)) * 0.04 // Çok küçük
        return applyBumpDistortion(to: image, center: center, radius: radius, scale: intensity * 0.1) // Çok hafif
    }
    
    private func applyNoseSlimming(to image: UIImage, intensity: Float) -> UIImage {
        // Burun için çok küçük ve hassas
        let center = CGPoint(x: image.size.width * 0.5, y: image.size.height * 0.42)
        let radius = Float(min(image.size.width, image.size.height)) * 0.03 // Çok küçük
        return applyPinchDistortion(to: image, center: center, radius: radius, scale: 1.0 + intensity * 0.08) // Minimal
    }
    
    private func applyEyeEnlargement(to image: UIImage, intensity: Float) -> UIImage {
        let eyeRadius = Float(min(image.size.width, image.size.height)) * 0.04 // Küçük radius
        let scale = intensity * 0.08 // Çok hafif büyültme
        
        // Sol göz
        let leftEyeCenter = CGPoint(x: image.size.width * 0.38, y: image.size.height * 0.38)
        var result = applyBumpDistortion(to: image, center: leftEyeCenter, radius: eyeRadius, scale: scale)
        
        // Sağ göz
        let rightEyeCenter = CGPoint(x: image.size.width * 0.62, y: image.size.height * 0.38)
        result = applyBumpDistortion(to: result, center: rightEyeCenter, radius: eyeRadius, scale: scale)
        
        return result
    }
    
    // MARK: - Beauty Tools
    private func applySkinSmoothing(to image: UIImage, intensity: Float) -> UIImage {
        guard let ciImage = CIImage(image: image) else { return image }
        guard let filter = CIFilter(name: "CIGaussianBlur") else { return image }
        
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        filter.setValue(intensity * 1.5, forKey: kCIInputRadiusKey)
        
        guard let outputImage = filter.outputImage else { return image }
        guard let cgImage = ciContext.createCGImage(outputImage, from: outputImage.extent) else { return image }
        return UIImage(cgImage: cgImage)
    }
    
    private func applyBlemishRemoval(to image: UIImage, intensity: Float) -> UIImage {
        guard let ciImage = CIImage(image: image) else { return image }
        guard let filter = CIFilter(name: "CINoiseReduction") else { return image }
        
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        filter.setValue(intensity * 0.1, forKey: "inputNoiseLevel")
        
        guard let outputImage = filter.outputImage else { return image }
        guard let cgImage = ciContext.createCGImage(outputImage, from: outputImage.extent) else { return image }
        return UIImage(cgImage: cgImage)
    }
    
    private func applyTeethWhitening(to image: UIImage, intensity: Float) -> UIImage {
        guard let ciImage = CIImage(image: image) else { return image }
        guard let filter = CIFilter(name: "CIColorControls") else { return image }
        
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        filter.setValue(1.0 + (intensity * 0.15), forKey: "inputBrightness")
        filter.setValue(0.9 + (intensity * 0.2), forKey: "inputSaturation")
        
        guard let outputImage = filter.outputImage else { return image }
        guard let cgImage = ciContext.createCGImage(outputImage, from: outputImage.extent) else { return image }
        return UIImage(cgImage: cgImage)
    }
    
    // MARK: - Distortion Helpers
    private func applyBumpDistortion(to image: UIImage, center: CGPoint, radius: Float, scale: Float) -> UIImage {
        guard let ciImage = CIImage(image: image) else { return image }
        guard let filter = CIFilter(name: "CIBumpDistortion") else { return image }
        
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        filter.setValue(CIVector(cgPoint: center), forKey: kCIInputCenterKey)
        filter.setValue(radius, forKey: kCIInputRadiusKey)
        filter.setValue(scale, forKey: kCIInputScaleKey)
        
        guard let outputImage = filter.outputImage else { return image }
        guard let cgImage = ciContext.createCGImage(outputImage, from: outputImage.extent) else { return image }
        return UIImage(cgImage: cgImage)
    }
    
    private func applyPinchDistortion(to image: UIImage, center: CGPoint, radius: Float, scale: Float) -> UIImage {
        guard let ciImage = CIImage(image: image) else { return image }
        guard let filter = CIFilter(name: "CIPinchDistortion") else { return image }
        
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        filter.setValue(CIVector(cgPoint: center), forKey: kCIInputCenterKey)
        filter.setValue(radius, forKey: kCIInputRadiusKey)
        filter.setValue(scale, forKey: kCIInputScaleKey)
        
        guard let outputImage = filter.outputImage else { return image }
        guard let cgImage = ciContext.createCGImage(outputImage, from: outputImage.extent) else { return image }
        return UIImage(cgImage: cgImage)
    }
    
    // MARK: - Public Interface
    func configure(with image: UIImage) {
        originalImage = image
        imageView.image = image
        currentEditedImage = image
    }
}
