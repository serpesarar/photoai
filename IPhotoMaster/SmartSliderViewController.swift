//
//  SmartSliderViewController.swift
//  AI Photo Master - Akıllı Slider Sistemi
//

import UIKit
import SnapKit
import CoreImage

// MARK: - Filter Preset Data Models
struct FilterPreset {
    let name: String
    let icon: String
    let adjustments: [String: Float]
}

struct ImageAdjustments {
    var exposure: Float = 0.0
    var contrast: Float = 0.0
    var brightness: Float = 0.0
    var saturation: Float = 0.0
    var temperature: Float = 0.0
    var shadows: Float = 0.0
    var highlights: Float = 0.0
    var whites: Float = 0.0
    var blacks: Float = 0.0
    var sharpness: Float = 0.0
    var vibrance: Float = 0.0
}

// MARK: - Smart Slider View Controller
class SmartSliderViewController: UIViewController {
    
    // MARK: - UI Elements
    private let backgroundView = UIView()
    private let imageView = UIImageView()
    private let presetScrollView = UIScrollView()
    private let presetStackView = UIStackView()
    private let sliderContainerView = UIView()
    private let intensitySlider = UISlider()
    private let intensityLabel = UILabel()
    private let applyButton = UIButton()
    private let cancelButton = UIButton()
    
    // MARK: - Properties
    var originalImage: UIImage?
    var onImageProcessed: ((UIImage) -> Void)?
    
    private var selectedPreset: FilterPreset?
    private var currentAdjustments = ImageAdjustments()
    private let ciContext = CIContext()
    
    private let resetButton = UIButton()
    
    // MARK: - Filter Presets
    private let filterPresets: [FilterPreset] = [
        FilterPreset(
            name: "Doğal Işıltı",
            icon: "sun.max.fill",
            adjustments: [
                "exposure": 10,
                "contrast": -5,
                "brightness": 8,
                "saturation": 6,
                "temperature": 5,
                "shadows": 10,
                "sharpness": -5
            ]
        ),
        FilterPreset(
            name: "Yaz Vibes",
            icon: "beach.umbrella.fill",
            adjustments: [
                "exposure": 15,
                "contrast": 8,
                "brightness": 5,
                "saturation": 12,
                "temperature": 8,
                "shadows": -5,
                "sharpness": 8
            ]
        ),
        FilterPreset(
            name: "Soft & Airy",
            icon: "cloud.fill",
            adjustments: [
                "exposure": 5,      // Daha da düşürdük
                "contrast": -3,     // Daha yumuşak
                "brightness": 3,    // Minimal
                "vibrance": 5,      // Düşük
                "saturation": 2     // Çok düşük - whites/blacks kaldırdık
            ]
        ),
        FilterPreset(
            name: "Golden Hour",
            icon: "sunset.fill",
            adjustments: [
                "exposure": 10,
                "contrast": 2,
                "highlights": 8,
                "temperature": 10,
                "vibrance": 8,
                "saturation": 6
            ]
        ),
        FilterPreset(
            name: "Vivid Pop",
            icon: "burst.fill",
            adjustments: [
                "exposure": 5,      // 8'den 5'e
                "contrast": 8,      // 12'den 8'e düşürdük
                "saturation": 10,   // 15'ten 10'a düşürdük
                "vibrance": 8,      // 10'dan 8'e
                "whites": 3,        // 5'ten 3'e düşürdük
                "blacks": -3        // -5'ten -3'e yumuşattık
            ]
        ),
        FilterPreset(
            name: "Moody Portrait",
            icon: "person.fill",
            adjustments: [
                "exposure": -5,
                "contrast": 15,
                "shadows": -10,
                "blacks": -8,
                "temperature": 4,
                "sharpness": 10,
                "saturation": -5
            ]
        ),
        FilterPreset(
            name: "Pastel Dream",
            icon: "paintpalette.fill",
            adjustments: [
                "exposure": 6,
                "contrast": -12,
                "saturation": -8,
                "vibrance": 10,
                "shadows": 5,
                "whites": 8,
                "temperature": 6
            ]
        )
    ]
    
    // MARK: - Lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setupPresets()
        setupSlider()
    }
    
    // MARK: - UI Setup
    private func setupUI() {
        view.backgroundColor = UIColor.black.withAlphaComponent(0.9)
        
        // Background blur effect
        let blurEffect = UIBlurEffect(style: .systemMaterialDark)
        let blurView = UIVisualEffectView(effect: blurEffect)
        view.addSubview(blurView)
        blurView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        
        // Image view setup
        imageView.contentMode = .scaleAspectFit
        imageView.layer.cornerRadius = 12
        imageView.clipsToBounds = true
        view.addSubview(imageView)
        
        // Preset scroll view
        presetScrollView.showsHorizontalScrollIndicator = false
        presetScrollView.alwaysBounceHorizontal = true
        view.addSubview(presetScrollView)
        
        presetStackView.axis = .horizontal
        presetStackView.spacing = 15
        presetStackView.alignment = .center
        presetScrollView.addSubview(presetStackView)
        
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
        intensitySlider.addTarget(self, action: #selector(sliderValueChanged), for: .valueChanged)
        sliderContainerView.addSubview(intensitySlider)
        
        // Action buttons
        setupActionButtons()
        setupConstraints()
    }
    
    private func setupActionButtons() {
        cancelButton.setTitle("İptal", for: .normal)
        cancelButton.setTitleColor(.systemRed, for: .normal)
        cancelButton.backgroundColor = UIColor.systemGray6.withAlphaComponent(0.9)
        cancelButton.layer.cornerRadius = 12
        cancelButton.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)
        
        applyButton.setTitle("Uygula", for: .normal)
        applyButton.setTitleColor(.white, for: .normal)
        applyButton.backgroundColor = .systemBlue
        applyButton.layer.cornerRadius = 12
        applyButton.addTarget(self, action: #selector(applyTapped), for: .touchUpInside)
        
        resetButton.setTitle("Sıfırla", for: .normal)
        resetButton.setTitleColor(.systemOrange, for: .normal)
        resetButton.backgroundColor = UIColor.systemGray6.withAlphaComponent(0.9)
        resetButton.layer.cornerRadius = 12
        resetButton.addTarget(self, action: #selector(resetTapped), for: .touchUpInside)
        
        view.addSubview(cancelButton)
        view.addSubview(resetButton)
        view.addSubview(applyButton)
    }
    
    private func setupPresets() {
        for preset in filterPresets {
            let presetView = createPresetView(for: preset)
            presetStackView.addArrangedSubview(presetView)
        }
    }
    
    private func createPresetView(for preset: FilterPreset) -> UIView {
        let containerView = UIView()
        containerView.backgroundColor = UIColor.systemGray5.withAlphaComponent(0.8)
        containerView.layer.cornerRadius = 15
        containerView.layer.borderWidth = 2
        containerView.layer.borderColor = UIColor.clear.cgColor
        
        let iconView = UIImageView()
        iconView.image = UIImage(systemName: preset.icon)
        iconView.tintColor = UIColor(red: 1.0, green: 0.4, blue: 0.3, alpha: 0.8)
        iconView.contentMode = .scaleAspectFit
        
        let nameLabel = UILabel()
        nameLabel.text = preset.name
        nameLabel.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        nameLabel.textColor = .label
        nameLabel.textAlignment = .center
        nameLabel.numberOfLines = 2
        
        containerView.addSubview(iconView)
        containerView.addSubview(nameLabel)
        
        // Layout
        containerView.snp.makeConstraints { make in
            make.width.equalTo(80)
            make.height.equalTo(80)
        }
        
        iconView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(8)
            make.centerX.equalToSuperview()
            make.size.equalTo(24)
        }
        
        nameLabel.snp.makeConstraints { make in
            make.top.equalTo(iconView.snp.bottom).offset(4)
            make.leading.trailing.equalToSuperview().inset(4)
            make.bottom.equalToSuperview().inset(4)
        }
        
        // Tap gesture
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(presetTapped(_:)))
        containerView.addGestureRecognizer(tapGesture)
        containerView.tag = filterPresets.firstIndex(where: { $0.name == preset.name }) ?? 0
        
        return containerView
    }
    
    private func setupSlider() {
        intensitySlider.isEnabled = false
    }
    
    private func setupConstraints() {
        imageView.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(20)
            make.leading.trailing.equalToSuperview().inset(20)
            make.height.equalTo(300)
        }
        
        presetScrollView.snp.makeConstraints { make in
            make.top.equalTo(imageView.snp.bottom).offset(20)
            make.leading.trailing.equalToSuperview()
            make.height.equalTo(100)
        }
        
        presetStackView.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(UIEdgeInsets(top: 10, left: 20, bottom: 10, right: 20))
            make.height.equalTo(80)
        }
        
        sliderContainerView.snp.makeConstraints { make in
            make.top.equalTo(presetScrollView.snp.bottom).offset(20)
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
    @objc private func presetTapped(_ sender: UITapGestureRecognizer) {
        guard let containerView = sender.view else { return }
        let presetIndex = containerView.tag
        
        // Reset all preset views
        for case let presetView in presetStackView.arrangedSubviews {
            presetView.layer.borderColor = UIColor.clear.cgColor
            presetView.transform = CGAffineTransform.identity
        }
        
        // Highlight selected preset
        containerView.layer.borderColor = UIColor.systemBlue.cgColor
        UIView.animate(withDuration: 0.2) {
            containerView.transform = CGAffineTransform(scaleX: 1.1, y: 1.1)
        }
        
        // Select preset and enable slider
        selectedPreset = filterPresets[presetIndex]
        intensitySlider.isEnabled = true
        intensitySlider.value = 0.0
        intensityLabel.text = "Yoğunluk: 0%"
        
        print("Preset seçildi: \(selectedPreset?.name ?? "Unknown")")
    }
    
    @objc private func sliderValueChanged() {
        let intensity = intensitySlider.value
        intensityLabel.text = "Yoğunluk: \(Int(intensity * 100))%"
        
        guard let preset = selectedPreset, let originalImage = originalImage else {
            print("❌ Preset veya original image yok")
            return
        }
        
        print("🔄 Filter uygulanıyor: \(preset.name), Yoğunluk: \(Int(intensity * 100))%")
        
        // Apply filter with intensity
        let processedImage = applyPresetWithIntensity(to: originalImage, preset: preset, intensity: intensity)
        
        DispatchQueue.main.async { [weak self] in
            self?.imageView.image = processedImage
            print("✅ Image güncellendi")
        }
    }
    
    @objc private func applyTapped() {
        guard let processedImage = imageView.image else { return }
        onImageProcessed?(processedImage)
        dismiss(animated: true)
    }
    
    @objc private func resetTapped() {
        // Orijinal fotoğrafı geri yükle
        guard let originalImage = originalImage else { return }
        
        imageView.image = originalImage
        
        // Slider'ı sıfırla
        intensitySlider.value = 0.0
        intensityLabel.text = "Yoğunluk: 0%"
        
        // Preset seçimini kaldır
        selectedPreset = nil
        intensitySlider.isEnabled = false
        
        // Tüm preset görünümlerini sıfırla
        for case let presetView in presetStackView.arrangedSubviews {
            presetView.layer.borderColor = UIColor.clear.cgColor
            presetView.transform = CGAffineTransform.identity
        }
        
        print("Fotoğraf orijinal haline döndürüldü")
    }
    
    @objc private func cancelTapped() {
        dismiss(animated: true)
    }
    
    // MARK: - Image Processing
    private func applyPresetWithIntensity(to image: UIImage, preset: FilterPreset, intensity: Float) -> UIImage {
        guard let ciImage = CIImage(image: image) else { return image }
        
        var outputImage = ciImage
        
        // Apply each adjustment with intensity
        for (adjustment, maxValue) in preset.adjustments {
            let adjustedValue = maxValue * intensity
            outputImage = applyAdjustment(to: outputImage, type: adjustment, value: adjustedValue)
        }
        
        // Convert back to UIImage
        guard let cgImage = ciContext.createCGImage(outputImage, from: outputImage.extent) else { return image }
        return UIImage(cgImage: cgImage)
    }
    
    private func applyAdjustment(to image: CIImage, type: String, value: Float) -> CIImage {
        switch type {
        case "exposure":
            guard let filter = CIFilter(name: "CIExposureAdjust") else { return image }
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(value / 10.0, forKey: "inputEV")
            return filter.outputImage ?? image
            
        case "contrast":
            guard let filter = CIFilter(name: "CIColorControls") else { return image }
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(1.0 + (value / 100.0), forKey: "inputContrast")
            return filter.outputImage ?? image
            
        case "brightness":
            guard let filter = CIFilter(name: "CIColorControls") else { return image }
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(value / 100.0, forKey: "inputBrightness")
            return filter.outputImage ?? image
            
        case "saturation":
            guard let filter = CIFilter(name: "CIColorControls") else { return image }
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(1.0 + (value / 100.0), forKey: "inputSaturation")
            return filter.outputImage ?? image
            
        case "temperature":
            guard let filter = CIFilter(name: "CITemperatureAndTint") else { return image }
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(CIVector(x: CGFloat(6500 + value * 100), y: 0), forKey: "inputNeutral")
            return filter.outputImage ?? image
            
        case "shadows":
            guard let filter = CIFilter(name: "CIShadowHighlight") else { return image }
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(value / 100.0, forKey: "inputShadowAmount")
            return filter.outputImage ?? image
            
        case "highlights":
            guard let filter = CIFilter(name: "CIShadowHighlight") else { return image }
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(value / 100.0, forKey: "inputHighlightAmount")
            return filter.outputImage ?? image
            
        case "sharpness":
            guard let filter = CIFilter(name: "CISharpenLuminance") else { return image }
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(value / 10.0, forKey: "inputSharpness")
            return filter.outputImage ?? image
            
        case "vibrance":
            guard let filter = CIFilter(name: "CIVibrance") else { return image }
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(value / 100.0, forKey: "inputAmount")
            return filter.outputImage ?? image
            
        case "whites":
            // Whites için brightness artırma
            guard let filter = CIFilter(name: "CIColorControls") else { return image }
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(1.0 + (value / 200.0), forKey: "inputBrightness")
            return filter.outputImage ?? image
            
        case "blacks":
            // Blacks için exposure azaltma
            guard let filter = CIFilter(name: "CIExposureAdjust") else { return image }
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(-(value / 50.0), forKey: "inputEV")
            return filter.outputImage ?? image
            
        default:
            return image
        }
    }
    
    // MARK: - Public Interface
    func configure(with image: UIImage) {
        originalImage = image
        imageView.image = image
    }
}
