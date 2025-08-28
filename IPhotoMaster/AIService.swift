//
//  AIService.swift
//  AIPhotoMaster
//
//  AI Öğrenme Sistemi - Kullanıcı tercihlerini öğrenen ve otomatik retouch yapan servis
//

import UIKit
import CoreML
import Vision
import CoreImage
import Alamofire

// MARK: - Photo Edit Model
struct PhotoEdit: Codable {
    let id: UUID
    let toolType: String
    let value: Float
    let timestamp: Date
    let imageHash: String  // Hangi tür fotoğrafa uygulandığını anlamak için
    
    init(toolType: String, value: Float, imageHash: String) {
        self.id = UUID()
        self.toolType = toolType
        self.value = value
        self.timestamp = Date()
        self.imageHash = imageHash
    }
}

// MARK: - Editing Session Model
struct EditingSession: Codable {
    let id: UUID
    let edits: [PhotoEdit]
    let beforeImageHash: String
    let afterImageHash: String
    let sessionDate: Date
    let userSatisfaction: Float? // 0.0 - 1.0, kullanıcı memnuniyeti
    
    init(edits: [PhotoEdit], beforeHash: String, afterHash: String) {
        self.id = UUID()
        self.edits = edits
        self.beforeImageHash = beforeHash
        self.afterImageHash = afterHash
        self.sessionDate = Date()
        self.userSatisfaction = nil
    }
}

// MARK: - AI Learning Model
struct AIUserPreference: Codable {
    let toolType: String
    let averageValue: Float
    let frequency: Int
    let preferredCombinations: [String] // Hangi araçları birlikte kullanıyor
    let imageTypes: [String] // Hangi tür fotoğraflarda kullanıyor (portrait, landscape, etc.)
}

// MARK: - AI Service Class
class AIService {
    
    static let shared = AIService()
    
    // MARK: - Properties
    var editingSessions: [EditingSession] = []
    private var userPreferences: [AIUserPreference] = []
    private let maxSessionsCount = 50 // Son 50 session'ı tut
    private let learningThreshold = 10 // 10 düzenleme sonrası öğrenmeye başla
    
    // Core ML ve Vision
    private var faceDetector: VNDetectFaceRectanglesRequest?
    private var imageClassifier: VNCoreMLRequest?
    
    // MARK: - Initialization
    private init() {
        loadSavedData()
        setupVisionRequests()
    }
    
    // MARK: - Vision Setup
    private func setupVisionRequests() {
        // Face Detection
        faceDetector = VNDetectFaceRectanglesRequest()
        
        // Image Classification (Gelecekte custom model için)
        setupImageClassifier()
    }
    
    private func setupImageClassifier() {
        // Custom Core ML model yüklenecek
        // Şimdilik built-in classifier kullanıyoruz
        guard let model = try? VNCoreMLModel(for: MLModel()) else { return }
        imageClassifier = VNCoreMLRequest(model: model)
    }
    
    // MARK: - Public Methods
    
    /// Kullanıcının düzenleme session'ını kaydet
    func recordEditingSession(_ edits: [PhotoEdit], beforeImage: UIImage?, afterImage: UIImage?) {
        guard !edits.isEmpty,
              let beforeHash = beforeImage?.hashString,
              let afterHash = afterImage?.hashString else { return }
        
        let session = EditingSession(edits: edits,
                                   beforeHash: beforeHash,
                                   afterHash: afterHash)
        
        editingSessions.append(session)
        
        // Maksimum session sayısını kontrol et
        if editingSessions.count > maxSessionsCount {
            editingSessions.removeFirst()
        }
        
        // Öğrenme başlasın mı kontrol et
        if editingSessions.count >= learningThreshold {
            updateUserPreferences()
        }
        
        saveData()
    }
    
    /// AI'dan otomatik düzenleme önerileri al
    func getAIRecommendations(for image: UIImage, completion: @escaping ([PhotoEdit]) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            
            let imageHash = image.hashString
            let imageType = self.classifyImageType(image)
            
            var recommendations: [PhotoEdit] = []
            
            // Kullanıcı tercihlerini analiz et
            for preference in self.userPreferences {
                // Bu tür fotoğrafta bu aracı kullanıyor mu?
                if preference.imageTypes.contains(imageType) {
                    let edit = PhotoEdit(toolType: preference.toolType,
                                       value: preference.averageValue,
                                       imageHash: imageHash)
                    recommendations.append(edit)
                }
            }
            
            // Face-specific recommendations
            self.addFaceSpecificRecommendations(for: image, to: &recommendations)
            
            DispatchQueue.main.async {
                completion(recommendations)
            }
        }
    }
    
    /// Otomatik retouch - AI'ın en iyi tahminleri
    func performAutoRetouch(on image: UIImage, completion: @escaping (UIImage?) -> Void) {
        getAIRecommendations(for: image) { recommendations in
            // En yüksek confidence'lı önerileri uygula
            let topRecommendations = Array(recommendations.prefix(5))
            
            // ImageProcessingService ile uygula
            let processor = ImageProcessingService()
            var processedImage = image
            
            for recommendation in topRecommendations {
                if let edited = processor.applyEditFromAI(recommendation, to: processedImage) {
                    processedImage = edited
                }
            }
            
            completion(processedImage)
        }
    }
    
    /// Kullanıcı memnuniyet skoru kaydet
    func recordUserSatisfaction(_ score: Float, for sessionId: UUID) {
        if let index = editingSessions.firstIndex(where: { $0.id == sessionId }) {
            // Yeni bir struct oluştur (struct immutable olduğu için)
            let updatedSession = editingSessions[index]
            // updatedSession.userSatisfaction = score // Bu satır çalışmayacak
            
            // Workaround: Yeni session oluştur
            let newSession = EditingSession(edits: updatedSession.edits,
                                          beforeHash: updatedSession.beforeImageHash,
                                          afterHash: updatedSession.afterImageHash)
            editingSessions[index] = newSession
            
            saveData()
        }
    }
    
    // MARK: - Private Methods
    
    private func updateUserPreferences() {
        var toolUsage: [String: (total: Float, count: Int, combinations: Set<String>, types: Set<String>)] = [:]
        
        // Son 20 session'ı analiz et
        let recentSessions = Array(editingSessions.suffix(20))
        
        for session in recentSessions {
            let sessionTools = Set(session.edits.map { $0.toolType })
            let imageType = classifyImageTypeFromHash(session.beforeImageHash)
            
            for edit in session.edits {
                if toolUsage[edit.toolType] == nil {
                    toolUsage[edit.toolType] = (0, 0, Set<String>(), Set<String>())
                }
                
                var current = toolUsage[edit.toolType]!
                current.total += edit.value
                current.count += 1
                current.combinations.formUnion(sessionTools)
                current.types.insert(imageType)
                toolUsage[edit.toolType] = current
            }
        }
        
        // Preferences'ları güncelle
        userPreferences = toolUsage.map { tool, usage in
            AIUserPreference(
                toolType: tool,
                averageValue: usage.total / Float(usage.count),
                frequency: usage.count,
                preferredCombinations: Array(usage.combinations),
                imageTypes: Array(usage.types)
            )
        }
        
        saveData()
    }
    
    private func classifyImageType(_ image: UIImage) -> String {
        // Basit klasifikasyon - Gelecekte AI ile geliştirilecek
        guard let cgImage = image.cgImage else { return "unknown" }
        
        let width = cgImage.width
        let height = cgImage.height
        let ratio = Float(width) / Float(height)
        
        // Yüz var mı kontrol et
        var hasFace = false
        let request = VNDetectFaceRectanglesRequest { request, error in
            if let faces = request.results as? [VNFaceObservation], !faces.isEmpty {
                hasFace = true
            }
        }
        
        let handler = VNImageRequestHandler(cgImage: cgImage)
        try? handler.perform([request])
        
        if hasFace {
            return "portrait"
        } else if ratio > 1.3 {
            return "landscape"
        } else if ratio < 0.8 {
            return "vertical"
        } else {
            return "square"
        }
    }
    
    private func classifyImageTypeFromHash(_ hash: String) -> String {
        // Hash'ten image type'ı tahmin et (basit implementation)
        // Gerçekte bu bilgiyi session kaydederken saklamamız lazım
        return "portrait" // Default
    }
    
    private func addFaceSpecificRecommendations(for image: UIImage, to recommendations: inout [PhotoEdit]) {
        guard let cgImage = image.cgImage else { return }
        
        let request = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage)
        
        do {
            try handler.perform([request])
            
            // VNDetectFaceRectanglesRequest zaten VNFaceObservation döndürür
            if let faces = request.results, !faces.isEmpty {
                // Yüz varsa yüz düzenleme araçlarını öner
                let faceEdits = [
                    PhotoEdit(toolType: "skinSmoothing", value: 0.3, imageHash: image.hashString),
                    PhotoEdit(toolType: "eyeEnhancement", value: 0.2, imageHash: image.hashString),
                    PhotoEdit(toolType: "teethWhitening", value: 0.4, imageHash: image.hashString)
                ]
                
                recommendations.append(contentsOf: faceEdits)
            }
        } catch {
            print("Face detection hatası: \(error)")
        }
    }// MARK: - Data Persistence
    
    private func saveData() {
        let encoder = JSONEncoder()
        
        // Sessions kaydet
        if let sessionsData = try? encoder.encode(editingSessions) {
            UserDefaults.standard.set(sessionsData, forKey: "AIEditingSessions")
        }
        
        // Preferences kaydet
        if let preferencesData = try? encoder.encode(userPreferences) {
            UserDefaults.standard.set(preferencesData, forKey: "AIUserPreferences")
        }
        
        UserDefaults.standard.synchronize()
    }
    
    private func loadSavedData() {
        let decoder = JSONDecoder()
        
        // Sessions yükle
        if let sessionsData = UserDefaults.standard.data(forKey: "AIEditingSessions"),
           let loadedSessions = try? decoder.decode([EditingSession].self, from: sessionsData) {
            editingSessions = loadedSessions
        }
        
        // Preferences yükle
        if let preferencesData = UserDefaults.standard.data(forKey: "AIUserPreferences"),
           let loadedPreferences = try? decoder.decode([AIUserPreference].self, from: preferencesData) {
            userPreferences = loadedPreferences
        }
    }
    
    // MARK: - Statistics Methods
    
    /// Kullanıcının en çok kullandığı araçları getir
    func getMostUsedTools() -> [String] {
        return userPreferences
            .sorted { $0.frequency > $1.frequency }
            .prefix(5)
            .map { $0.toolType }
    }
    
    /// Kullanıcının düzenleme geçmişi istatistikleri
    func getEditingStatistics() -> [String: Any] {
        return [
            "totalSessions": editingSessions.count,
            "averageEditsPerSession": editingSessions.isEmpty ? 0 : editingSessions.reduce(0) { $0 + $1.edits.count } / editingSessions.count,
            "mostUsedTools": getMostUsedTools(),
            "learningProgress": min(100, (editingSessions.count * 100) / learningThreshold)
        ]
    }
    
    /// Belirli bir araç için kullanıcının tercih ettiği değer aralığını getir
    func getPreferredValueRange(for toolType: String) -> (min: Float, max: Float, average: Float)? {
        let toolEdits = editingSessions.flatMap { $0.edits }.filter { $0.toolType == toolType }
        
        guard !toolEdits.isEmpty else { return nil }
        
        let values = toolEdits.map { $0.value }
        return (
            min: values.min() ?? 0,
            max: values.max() ?? 1,
            average: values.reduce(0, +) / Float(values.count)
        )
    }
    
    /// AI öğrenme sisteminin hazır olup olmadığını kontrol et
    var isAIReady: Bool {
        return editingSessions.count >= learningThreshold
    }
    
    /// Reset AI learning data
    func resetLearningData() {
        editingSessions.removeAll()
        userPreferences.removeAll()
        
        UserDefaults.standard.removeObject(forKey: "AIEditingSessions")
        UserDefaults.standard.removeObject(forKey: "AIUserPreferences")
        UserDefaults.standard.synchronize()
    }
}

// MARK: - UIImage Extension for Hashing
extension UIImage {
    /// Resim için basit hash string oluştur
    var hashString: String {
        guard let data = self.pngData() else { return "unknown" }
        return String(data.hashValue)
    }
}
