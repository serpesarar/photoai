//
//  ImageProcessingService.swift
//  AIPhotoMaster
//
//  Gelişmiş görsel işleme servisi - Akıllı kombine ayarlar ve yüz düzenleme
//

import UIKit
import CoreImage
import Vision
import Accelerate

class ImageProcessingService {
    
    // MARK: - Properties
    private let context = CIContext(options: [.useSoftwareRenderer: false])
    
    // MARK: - Smart Combined Adjustments
    
    /// Parlaklık + Sıcaklık Kombine Ayar
    func applyBrightnessWithWarmth(_ image: UIImage, intensity: Float) -> UIImage? {
        guard let ciImage = CIImage(image: image) else { return nil }
        
        // Intensity -1.0 ile +1.0 arasında
        let brightness = intensity * 0.5  // Parlaklık ayarı
        let temperature = calculateOptimalTemperature(for: brightness, image: ciImage)
        
        var outputImage = ciImage
        
        // Parlaklık ayarı
        if let brightnessFilter = CIFilter(name: "CIColorControls") {
            brightnessFilter.setValue(outputImage, forKey: kCIInputImageKey)
            brightnessFilter.setValue(brightness, forKey: kCIInputBrightnessKey)
            outputImage = brightnessFilter.outputImage ?? outputImage
        }
        
        // Sıcaklık ayarı
        if let tempFilter = CIFilter(name: "CITemperatureAndTint") {
            tempFilter.setValue(outputImage, forKey: kCIInputImageKey)
            tempFilter.setValue(CIVector(x: temperature, y: 0), forKey: "inputNeutral")
            outputImage = tempFilter.outputImage ?? outputImage
        }
        
        return renderImage(outputImage)
    }
    
    /// Kontrast + Keskinlik Kombine Ayar
    func applyContrastWithSharpness(_ image: UIImage, intensity: Float) -> UIImage? {
        guard let ciImage = CIImage(image: image) else { return nil }
        
        let contrast = 1.0 + (intensity * 0.5)  // 0.5 - 1.5 arası
        let sharpness = intensity * 2.0         // Keskinlik ayarı
        
        var outputImage = ciImage
        
        // Kontrast ayarı
        if let contrastFilter = CIFilter(name: "CIColorControls") {
            contrastFilter.setValue(outputImage, forKey: kCIInputImageKey)
            contrastFilter.setValue(contrast, forKey: kCIInputContrastKey)
            outputImage = contrastFilter.outputImage ?? outputImage
        }
        
        // Keskinlik ayarı
        if let sharpnessFilter = CIFilter(name: "CISharpenLuminance") {
            sharpnessFilter.setValue(outputImage, forKey: kCIInputImageKey)
            sharpnessFilter.setValue(sharpness, forKey: kCIInputSharpnessKey)
            outputImage = sharpnessFilter.outputImage ?? outputImage
        }
        
        return renderImage(outputImage)
    }
    
    /// Yumuşaklık + Cilt Düzeltme Kombine
    func applySoftnessWithSkinCorrection(_ image: UIImage, intensity: Float) -> UIImage? {
        guard let ciImage = CIImage(image: image) else { return nil }
        
        let group = DispatchGroup()
        var processedImage = ciImage
        
        group.enter()
        detectFaces(in: image) { [weak self] faceObservations in
            guard let self = self else {
                group.leave()
                return
            }
            
            var outputImage = ciImage
            
            // Genel yumuşaklık (Gaussian Blur hafif)
            if let blurFilter = CIFilter(name: "CIGaussianBlur") {
                blurFilter.setValue(outputImage, forKey: kCIInputImageKey)
                blurFilter.setValue(intensity * 0.5, forKey: kCIInputRadiusKey)
                
                if let blurredImage = blurFilter.outputImage {
                    // Orijinal ile blend et
                    outputImage = self.blendImages(original: outputImage,
                                                 processed: blurredImage,
                                                 intensity: intensity * 0.3)
                }
            }
            
            // Yüz bölgelerinde cilt düzeltme
            for faceObservation in faceObservations {
                outputImage = self.applySkinSmoothing(to: outputImage,
                                                    faceRect: faceObservation.boundingBox,
                                                    intensity: intensity)
            }
            
            processedImage = outputImage
            group.leave()
        }
        
        group.wait()
        return renderImage(processedImage)
    }
    
    // MARK: - Face Retouching Tools
    
    /// Leke Giderme (Blemish Removal)
    func removeBlemishes(_ image: UIImage, at points: [CGPoint]) -> UIImage? {
        guard let ciImage = CIImage(image: image) else { return nil }
        
        var outputImage = ciImage
        
        for point in points {
            // Her leke için healing algoritması
            outputImage = healSpot(in: outputImage, at: point, radius: 15.0)
        }
        
        return renderImage(outputImage)
    }
    
    /// Diş Beyazlatma (Teeth Whitening)
    func whitenTeeth(_ image: UIImage, intensity: Float) -> UIImage? {
        guard let ciImage = CIImage(image: image) else { return nil }
        
        let group = DispatchGroup()
        var processedImage = ciImage
        
        group.enter()
        detectFaceLandmarks(in: image) { [weak self] faceLandmarks in
            guard let self = self else {
                group.leave()
                return
            }
            
            var outputImage = ciImage
            
            for landmark in faceLandmarks {
                if let innerLips = landmark.innerLips {
                    // Diş bölgesini tespit et ve beyazlat
                    let teethRegion = self.getTeethRegion(from: innerLips)
                    outputImage = self.whitenRegion(outputImage, region: teethRegion, intensity: intensity)
                }
            }
            
            processedImage = outputImage
            group.leave()
        }
        
        group.wait()
        return renderImage(processedImage)
    }
    
    /// Göz Büyütme (Eye Enlargement)
    func enlargeEyes(_ image: UIImage, intensity: Float) -> UIImage? {
        guard let ciImage = CIImage(image: image) else { return nil }
        
        let group = DispatchGroup()
        var processedImage = ciImage
        
        group.enter()
        detectFaceLandmarks(in: image) { [weak self] faceLandmarks in
            guard let self = self else {
                group.leave()
                return
            }
            
            var outputImage = ciImage
            
            for landmark in faceLandmarks {
                // Sol göz
                if let leftEye = landmark.leftEye {
                    let eyeCenter = self.getCenterPoint(of: leftEye)
                    outputImage = self.bulgeDistortion(outputImage, center: eyeCenter, radius: 30, intensity: intensity)
                }
                
                // Sağ göz
                if let rightEye = landmark.rightEye {
                    let eyeCenter = self.getCenterPoint(of: rightEye)
                    outputImage = self.bulgeDistortion(outputImage, center: eyeCenter, radius: 30, intensity: intensity)
                }
            }
            
            processedImage = outputImage
            group.leave()
        }
        
        group.wait()
        return renderImage(processedImage)
    }
    
    /// Dudak Geliştirme (Lip Enhancement)
    func enhanceLips(_ image: UIImage, intensity: Float) -> UIImage? {
        guard let ciImage = CIImage(image: image) else { return nil }
        
        let group = DispatchGroup()
        var processedImage = ciImage
        
        group.enter()
        detectFaceLandmarks(in: image) { [weak self] faceLandmarks in
            guard let self = self else {
                group.leave()
                return
            }
            
            var outputImage = ciImage
            
            for landmark in faceLandmarks {
                if let outerLips = landmark.outerLips {
                    let lipCenter = self.getCenterPoint(of: outerLips)
                    // Dudakları büyült ve renkleri canlılaştır
                    outputImage = self.bulgeDistortion(outputImage, center: lipCenter, radius: 25, intensity: intensity * 0.3)
                    outputImage = self.enhanceLipColor(outputImage, lipRegion: outerLips, intensity: intensity)
                }
            }
            
            processedImage = outputImage
            group.leave()
        }
        
        group.wait()
        return renderImage(processedImage)
    }
    
    /// Göz Altı Morluk Giderme (Dark Circle Removal)
    func removeDarkCircles(_ image: UIImage, intensity: Float) -> UIImage? {
        guard let ciImage = CIImage(image: image) else { return nil }
        
        let group = DispatchGroup()
        var processedImage = ciImage
        
        group.enter()
        detectFaceLandmarks(in: image) { [weak self] faceLandmarks in
            guard let self = self else {
                group.leave()
                return
            }
            
            var outputImage = ciImage
            
            for landmark in faceLandmarks {
                // Sol göz altı
                if let leftEye = landmark.leftEye {
                    let underEyeRegion = self.getUnderEyeRegion(from: leftEye)
                    outputImage = self.brightenRegion(outputImage, region: underEyeRegion, intensity: intensity)
                }
                
                // Sağ göz altı
                if let rightEye = landmark.rightEye {
                    let underEyeRegion = self.getUnderEyeRegion(from: rightEye)
                    outputImage = self.brightenRegion(outputImage, region: underEyeRegion, intensity: intensity)
                }
            }
            
            processedImage = outputImage
            group.leave()
        }
        
        group.wait()
        return renderImage(processedImage)
    }
    
    /// Yüz Kontur Düzenleme (Face Contouring)
    func applyFaceContouring(_ image: UIImage, intensity: Float) -> UIImage? {
        guard let ciImage = CIImage(image: image) else { return nil }
        
        let group = DispatchGroup()
        var processedImage = ciImage
        
        group.enter()
        detectFaceLandmarks(in: image) { [weak self] faceLandmarks in
            guard let self = self else {
                group.leave()
                return
            }
            
            var outputImage = ciImage
            
            for landmark in faceLandmarks {
                if let faceContour = landmark.faceContour {
                    // Yanak kemiklerini belirginleştir
                    let cheekbones = self.getCheekbonePoints(from: faceContour)
                    for point in cheekbones {
                        outputImage = self.addShadowHighlight(outputImage, at: point, intensity: intensity)
                    }
                }
            }
            
            processedImage = outputImage
            group.leave()
        }
        
        group.wait()
        return renderImage(processedImage)
    }
    
    // MARK: - AI Integration Methods
    
    /// AI'dan gelen PhotoEdit'i uygula
    func applyEditFromAI(_ edit: PhotoEdit, to image: UIImage) -> UIImage? {
        switch edit.toolType {
        case "brightnessPlusWarmth":
            return applyBrightnessWithWarmth(image, intensity: edit.value)
        case "contrastPlusSharpness":
            return applyContrastWithSharpness(image, intensity: edit.value)
        case "softnessPlusSkin":
            return applySoftnessWithSkinCorrection(image, intensity: edit.value)
        case "skinSmoothing":
            return applySkinSmoothing(image, intensity: edit.value)
        case "teethWhitening":
            return whitenTeeth(image, intensity: edit.value)
        case "eyeEnhancement":
            return enlargeEyes(image, intensity: edit.value)
        case "lipEnhancement":
            return enhanceLips(image, intensity: edit.value)
        default:
            return image
        }
    }
    
    /// Genel düzenleme metodu
    func applyEdit(_ edit: PhotoEdit, to image: UIImage) -> UIImage? {
        return applyEditFromAI(edit, to: image)
    }
    
    // MARK: - Private Helper Methods
    
    private func calculateOptimalTemperature(for brightness: Float, image: CIImage) -> CGFloat {
        // Parlaklık artınca sıcaklık hafif azalsın (daha doğal görünsün)
        let baseTemperature: CGFloat = 6500 // Kelvin
        let adjustment = CGFloat(brightness) * -500 // Brightness artınca temperature azalsın
        return baseTemperature + adjustment
    }
    
    private func renderImage(_ ciImage: CIImage) -> UIImage? {
        guard let cgImage = context.createCGImage(ciImage, from: ciImage.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
    
    private func blendImages(original: CIImage, processed: CIImage, intensity: Float) -> CIImage {
        if let blendFilter = CIFilter(name: "CISourceOverCompositing") {
            // Processed image'in alpha'sını ayarla
            if let alphaFilter = CIFilter(name: "CIColorMatrix") {
                let alpha = CGFloat(intensity)
                alphaFilter.setValue(processed, forKey: kCIInputImageKey)
                alphaFilter.setValue(CIVector(x: 1, y: 1, z: 1, w: alpha), forKey: "inputAVector")
                
                if let alphaAdjustedImage = alphaFilter.outputImage {
                    blendFilter.setValue(alphaAdjustedImage, forKey: kCIInputImageKey)
                    blendFilter.setValue(original, forKey: kCIInputBackgroundImageKey)
                    return blendFilter.outputImage ?? original
                }
            }
        }
        return original
    }
    
    private func applySkinSmoothing(to image: CIImage, faceRect: CGRect, intensity: Float) -> CIImage {
        // Face region için Bilateral Filter benzeri smooth işlem
        let imageRect = image.extent
        let faceRegion = CGRect(
            x: faceRect.origin.x * imageRect.width,
            y: faceRect.origin.y * imageRect.height,
            width: faceRect.width * imageRect.width,
            height: faceRect.height * imageRect.height
        )
        
        // Sadece yüz bölgesini smooth'la
        if let maskFilter = CIFilter(name: "CIRadialGradient") {
            let center = CIVector(x: faceRegion.midX, y: faceRegion.midY)
            let radius = max(faceRegion.width, faceRegion.height) / 2
            
            maskFilter.setValue(center, forKey: "inputCenter")
            maskFilter.setValue(radius * 0.8, forKey: "inputRadius0")
            maskFilter.setValue(radius * 1.2, forKey: "inputRadius1")
            maskFilter.setValue(CIColor.white, forKey: "inputColor0")
            maskFilter.setValue(CIColor.clear, forKey: "inputColor1")
            
            if let mask = maskFilter.outputImage {
                // Gaussian blur with mask
                if let blurFilter = CIFilter(name: "CIGaussianBlur") {
                    blurFilter.setValue(image, forKey: kCIInputImageKey)
                    blurFilter.setValue(intensity * 2.0, forKey: kCIInputRadiusKey)
                    
                    if let blurredImage = blurFilter.outputImage,
                       let maskBlendFilter = CIFilter(name: "CIBlendWithAlphaMask") {
                        maskBlendFilter.setValue(image, forKey: kCIInputBackgroundImageKey)
                        maskBlendFilter.setValue(blurredImage, forKey: kCIInputImageKey)
                        maskBlendFilter.setValue(mask, forKey: kCIInputMaskImageKey)
                        return maskBlendFilter.outputImage ?? image
                    }
                }
            }
        }
        
        return image
    }
    
    func applySkinSmoothing(_ image: UIImage, intensity: Float) -> UIImage? {
        // Basit skin smoothing için tüm yüzü smooth'la
        guard let ciImage = CIImage(image: image) else { return nil }
        
        if let blurFilter = CIFilter(name: "CIGaussianBlur") {
            blurFilter.setValue(ciImage, forKey: kCIInputImageKey)
            blurFilter.setValue(intensity * 1.5, forKey: kCIInputRadiusKey)
            
            if let blurredImage = blurFilter.outputImage {
                let blended = blendImages(original: ciImage, processed: blurredImage, intensity: intensity * 0.6)
                return renderImage(blended)
            }
        }
        
        return image
    }
    
    // MARK: - Face Detection Methods
    
    private func detectFaces(in image: UIImage, completion: @escaping ([VNFaceObservation]) -> Void) {
        guard let cgImage = image.cgImage else {
            completion([])
            return
        }
        
        let request = VNDetectFaceRectanglesRequest { (request: VNRequest, error: Error?) in
            guard let faces = request.results as? [VNFaceObservation] else {
                completion([])
                return
            }
            completion(faces)
        }
        
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try handler.perform([request])
            } catch {
                print("Face detection error: \(error)")
                DispatchQueue.main.async {
                    completion([])
                }
            }
        }
    }
    
    private func detectFaceLandmarks(in image: UIImage, completion: @escaping ([VNFaceLandmarks2D]) -> Void) {
        guard let cgImage = image.cgImage else {
            completion([])
            return
        }
        
        let request = VNDetectFaceLandmarksRequest { (request: VNRequest, error: Error?) in
            guard let faces = request.results as? [VNFaceObservation] else {
                completion([])
                return
            }
            
            let landmarks = faces.compactMap { $0.landmarks }
            completion(landmarks)
        }
        
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try handler.perform([request])
            } catch {
                print("Face landmark detection error: \(error)")
                DispatchQueue.main.async {
                    completion([])
                }
            }
        }
    }
    
    // MARK: - Geometric Helper Methods
    
    private func getCenterPoint(of landmark: VNFaceLandmarkRegion2D) -> CGPoint {
        let points = landmark.normalizedPoints
        guard !points.isEmpty else { return .zero }
        
        let sumX = points.reduce(0) { $0 + $1.x }
        let sumY = points.reduce(0) { $0 + $1.y }
        
        return CGPoint(x: sumX / CGFloat(points.count),
                      y: sumY / CGFloat(points.count))
    }
    
    private func getTeethRegion(from innerLips: VNFaceLandmarkRegion2D) -> [CGPoint] {
        // Inner lips'ten diş bölgesini tahmin et
        let points = innerLips.normalizedPoints
        guard !points.isEmpty else { return [] }
        
        // Alt ve üst dudağın ortası diş bölgesi
        return Array(points.dropFirst().dropLast())
    }
    
    private func getUnderEyeRegion(from eye: VNFaceLandmarkRegion2D) -> [CGPoint] {
        let points = eye.normalizedPoints
        guard !points.isEmpty else { return [] }
        
        // Göz altı bölgesini hesapla
        let eyeCenter = getCenterPoint(of: eye)
        return [CGPoint(x: eyeCenter.x, y: eyeCenter.y - 0.02)] // Biraz aşağısı
    }
    
    private func getCheekbonePoints(from faceContour: VNFaceLandmarkRegion2D) -> [CGPoint] {
        let points = faceContour.normalizedPoints
        guard !points.isEmpty else { return [] }
        
        // Yanak kemiklerinin olduğu noktaları seç
        let midIndex = points.count / 2
        let leftCheek = points[midIndex / 2]
        let rightCheek = points[midIndex + midIndex / 2]
        
        return [leftCheek, rightCheek]
    }
    
    // MARK: - Advanced Filtering Methods
    
    private func healSpot(in image: CIImage, at point: CGPoint, radius: CGFloat) -> CIImage {
        // Spot healing için surrounding area'dan patch al
        // Basit implementasyon - gelecekte daha gelişmiş healing
        if let medianFilter = CIFilter(name: "CIMedianFilter") {
            medianFilter.setValue(image, forKey: kCIInputImageKey)
            return medianFilter.outputImage ?? image
        }
        return image
    }
    
    private func whitenRegion(_ image: CIImage, region: [CGPoint], intensity: Float) -> CIImage {
        // Belirli bölgeyi beyazlat
        if let colorFilter = CIFilter(name: "CIColorControls") {
            colorFilter.setValue(image, forKey: kCIInputImageKey)
            colorFilter.setValue(1.0 + intensity * 0.3, forKey: kCIInputBrightnessKey)
            colorFilter.setValue(1.0 - intensity * 0.2, forKey: kCIInputSaturationKey)
            return colorFilter.outputImage ?? image
        }
        return image
    }
    
    private func bulgeDistortion(_ image: CIImage, center: CGPoint, radius: CGFloat, intensity: Float) -> CIImage {
        // Büyütme efekti için bulge distortion
        if let bulgeFilter = CIFilter(name: "CIBumpDistortion") {
            bulgeFilter.setValue(image, forKey: kCIInputImageKey)
            bulgeFilter.setValue(CIVector(x: center.x * image.extent.width,
                                        y: center.y * image.extent.height), forKey: kCIInputCenterKey)
            bulgeFilter.setValue(radius, forKey: kCIInputRadiusKey)
            bulgeFilter.setValue(intensity, forKey: kCIInputScaleKey)
            return bulgeFilter.outputImage ?? image
        }
        return image
    }
    
    private func brightenRegion(_ image: CIImage, region: [CGPoint], intensity: Float) -> CIImage {
        // Belirli bölgeyi aydınlat
        if let brightnessFilter = CIFilter(name: "CIColorControls") {
            brightnessFilter.setValue(image, forKey: kCIInputImageKey)
            brightnessFilter.setValue(intensity * 0.4, forKey: kCIInputBrightnessKey)
            return brightnessFilter.outputImage ?? image
        }
        return image
    }
    
    private func enhanceLipColor(_ image: CIImage, lipRegion: VNFaceLandmarkRegion2D, intensity: Float) -> CIImage {
        // Dudak rengini canlılaştır
        if let vibranceFilter = CIFilter(name: "CIVibrance") {
            vibranceFilter.setValue(image, forKey: kCIInputImageKey)
            vibranceFilter.setValue(intensity * 0.5, forKey: "inputAmount")
            return vibranceFilter.outputImage ?? image
        }
        return image
    }
    
    private func addShadowHighlight(_ image: CIImage, at point: CGPoint, intensity: Float) -> CIImage {
        // Shadow/Highlight efekti ekle
        if let shadowFilter = CIFilter(name: "CIHighlightShadowAdjust") {
            shadowFilter.setValue(image, forKey: kCIInputImageKey)
            shadowFilter.setValue(intensity * 0.3, forKey: "inputShadowAmount")
            shadowFilter.setValue(intensity * 0.2, forKey: "inputHighlightAmount")
            return shadowFilter.outputImage ?? image
        }
        return image
    }
}
