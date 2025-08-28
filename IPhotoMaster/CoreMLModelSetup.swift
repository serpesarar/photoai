//
//  CoreMLModelSetup.swift
//  IPhotoMaster
//
//  Created by Melih Can Odacıoğlu on 25.08.2025.
//

//
//  CoreMLModelSetup.swift
//  AIPhotoMaster
//
//  Core ML model kurulumu ve yönetimi
//

import CoreML
import Vision
import UIKit
import Alamofire

class CoreMLModelManager {
    
    static let shared = CoreMLModelManager()
    
    // MARK: - Properties
    private var photoAnalysisModel: MLModel?
    private var faceAnalysisModel: VNCoreMLModel?
    
    // MARK: - Initialization
    private init() {
        setupModels()
    }
    
    // MARK: - Model Setup
    private func setupModels() {
        // Şimdilik Apple'ın built-in modellerini kullanacağız
        // Gelecekte custom model eklenebilir
        
        setupImageClassificationModel()
        setupFaceAnalysisModel()
    }
    
    private func setupImageClassificationModel() {
        // Apple'ın MobileNetV2 modelini kullan
        let config = MLModelConfiguration()
        config.computeUnits = .all // CPU, GPU, Neural Engine hepsini kullan

        // Built-in model kullan (custom model olmadığı için)
        // Gerçek uygulamada kendi modelinizi buraya yükleyeceksiniz
        print("Image classification model hazır")
    }
    
    private func setupFaceAnalysisModel() {
        // Vision framework'ün built-in face detection'ını kullan
        print("Face analysis model hazır")
    }
    
    // MARK: - Public Methods
    
    /// Fotoğrafı analiz et ve kategorisini belirle
    func analyzePhotoCategory(_ image: UIImage, completion: @escaping (PhotoCategory) -> Void) {
        guard let cgImage = image.cgImage else {
            completion(.unknown)
            return
        }
        
        DispatchQueue.global(qos: .userInitiated).async {
            // Basit analiz - gerçek AI modeli olmadığı için
            let category = self.simpleImageAnalysis(cgImage)
            
            DispatchQueue.main.async {
                completion(category)
            }
        }
    }
    
    /// Yüz özelliklerini analiz et
    func analyzeFaceFeatures(_ image: UIImage, completion: @escaping ([FaceFeature]) -> Void) {
        guard let cgImage = image.cgImage else {
            completion([])
            return
        }
        
        let request = VNDetectFaceRectanglesRequest { request, error in
            guard let faces = request.results as? [VNFaceObservation] else {
                completion([])
                return
            }
            
            let features = faces.map { face in
                FaceFeature(
                    boundingBox: face.boundingBox,
                    confidence: face.confidence,
                    needsSkinSmoothing: true, // Basit tahmin
                    needsEyeEnhancement: true,
                    needsTeethWhitening: self.hasVisibleTeeth(face)
                )
            }
            
            DispatchQueue.main.async {
                completion(features)
            }
        }
        
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try? handler.perform([request])
    }
    
    /// AI önerilerini oluştur
    func generateRecommendations(for image: UIImage,
                               userHistory: [PhotoEdit],
                               completion: @escaping ([PhotoEdit]) -> Void) {
        
        analyzePhotoCategory(image) { category in
            self.analyzeFaceFeatures(image) { faceFeatures in
                
                var recommendations: [PhotoEdit] = []
                
                // Kategori bazlı öneriler
                switch category {
                case .portrait:
                    recommendations.append(contentsOf: self.getPortraitRecommendations(image, faceFeatures: faceFeatures))
                case .landscape:
                    recommendations.append(contentsOf: self.getLandscapeRecommendations(image))
                case .food:
                    recommendations.append(contentsOf: self.getFoodRecommendations(image))
                case .lowLight:
                    recommendations.append(contentsOf: self.getLowLightRecommendations(image))
                default:
                    recommendations.append(contentsOf: self.getGeneralRecommendations(image))
                }
                
                // Kullanıcı geçmişi bazlı öneriler
                recommendations.append(contentsOf: self.getUserBasedRecommendations(userHistory))
                
                completion(recommendations)
            }
        }
    }
    
    // MARK: - Private Analysis Methods
    
    private func simpleImageAnalysis(_ cgImage: CGImage) -> PhotoCategory {
        let width = cgImage.width
        let height = cgImage.height
        let aspectRatio = Float(width) / Float(height)
        
        // Basit kategori belirleme
        if aspectRatio > 1.5 {
            return .landscape
        } else if aspectRatio < 0.8 {
            return .portrait
        } else {
            // Ortalama parlaklık kontrolü
            let averageBrightness = calculateAverageBrightness(cgImage)
            return averageBrightness < 0.3 ? .lowLight : .general
        }
    }
    
    private func calculateAverageBrightness(_ cgImage: CGImage) -> Float {
        // Basit parlaklık hesaplama
        // Gerçek uygulamada daha gelişmiş algoritma kullanılacak
        return 0.5 // Placeholder
    }
    
    private func hasVisibleTeeth(_ face: VNFaceObservation) -> Bool {
        // Basit tahmin - gerçek uygulamada landmark detection kullanılacak
        return face.confidence > 0.8 // Yüksek confidence = muhtemelen gülüyor
    }
    
    // MARK: - Recommendation Methods
    
    private func getPortraitRecommendations(_ image: UIImage, faceFeatures: [FaceFeature]) -> [PhotoEdit] {
        var recommendations: [PhotoEdit] = []
        
        if !faceFeatures.isEmpty {
            recommendations.append(PhotoEdit(toolType: "skinSmoothing", value: 0.3, imageHash: image.hashString))
            recommendations.append(PhotoEdit(toolType: "brightnessPlusWarmth", value: 0.2, imageHash: image.hashString))
            
            if faceFeatures.first?.needsEyeEnhancement == true {
                recommendations.append(PhotoEdit(toolType: "eyeEnhancement", value: 0.25, imageHash: image.hashString))
            }
            
            if faceFeatures.first?.needsTeethWhitening == true {
                recommendations.append(PhotoEdit(toolType: "teethWhitening", value: 0.4, imageHash: image.hashString))
            }
        }
        
        return recommendations
    }
    
    private func getLandscapeRecommendations(_ image: UIImage) -> [PhotoEdit] {
        return [
            PhotoEdit(toolType: "contrastPlusSharpness", value: 0.3, imageHash: image.hashString),
            PhotoEdit(toolType: "brightnessPlusWarmth", value: 0.1, imageHash: image.hashString)
        ]
    }
    
    private func getFoodRecommendations(_ image: UIImage) -> [PhotoEdit] {
        return [
            PhotoEdit(toolType: "brightnessPlusWarmth", value: 0.4, imageHash: image.hashString),
            PhotoEdit(toolType: "contrastPlusSharpness", value: 0.2, imageHash: image.hashString)
        ]
    }
    
    private func getLowLightRecommendations(_ image: UIImage) -> [PhotoEdit] {
        return [
            PhotoEdit(toolType: "brightnessPlusWarmth", value: 0.6, imageHash: image.hashString),
            PhotoEdit(toolType: "contrastPlusSharpness", value: -0.1, imageHash: image.hashString)
        ]
    }
    
    private func getGeneralRecommendations(_ image: UIImage) -> [PhotoEdit] {
        return [
            PhotoEdit(toolType: "brightnessPlusWarmth", value: 0.1, imageHash: image.hashString)
        ]
    }
    
    private func getUserBasedRecommendations(_ history: [PhotoEdit]) -> [PhotoEdit] {
        // Kullanıcının en çok kullandığı araçları analiz et
        var toolFrequency: [String: Int] = [:]
        var toolAverages: [String: Float] = [:]
        
        for edit in history {
            toolFrequency[edit.toolType, default: 0] += 1
            toolAverages[edit.toolType, default: 0] += edit.value
        }
        
        // Ortalama değerleri hesapla
        for (tool, total) in toolAverages {
            if let count = toolFrequency[tool], count > 0 {
                toolAverages[tool] = total / Float(count)
            }
        }
        
        // En çok kullanılan araçlardan öneriler oluştur
        let topTools = toolFrequency.sorted { $0.value > $1.value }.prefix(3)
        
        return topTools.compactMap { tool, _ in
            guard let averageValue = toolAverages[tool] else { return nil }
            return PhotoEdit(toolType: tool, value: averageValue * 0.8, imageHash: "recommendation")
        }
    }
}

// MARK: - Supporting Models
enum PhotoCategory {
    case portrait
    case landscape
    case food
    case lowLight
    case general
    case unknown
}

struct FaceFeature {
    let boundingBox: CGRect
    let confidence: Float
    let needsSkinSmoothing: Bool
    let needsEyeEnhancement: Bool
    let needsTeethWhitening: Bool
}

// MARK: - AI Service Extension
extension AIService {
    
    /// Core ML Manager ile entegrasyon
    func getEnhancedRecommendations(for image: UIImage, completion: @escaping ([PhotoEdit]) -> Void) {
        CoreMLModelManager.shared.generateRecommendations(
            for: image,
            userHistory: editingSessions.flatMap { $0.edits }
        ) { recommendations in
            completion(recommendations)
        }
    }
}
