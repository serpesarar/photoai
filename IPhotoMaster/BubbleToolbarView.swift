//
//  BubbleToolbarView.swift
//  IPhotoMaster
//
//  Created by Melih Can Odacıoğlu on 25.08.2025.
////
//  BubbleToolbarView.swift
//  AIPhotoMaster
//
//  Balon şeklinde toolbar - Ana kategoriler büyük, alt araçlar küçük
//

import UIKit
import SnapKit

// MARK: - Delegate Protocol
protocol BubbleToolbarDelegate: AnyObject {
    func didSelectTool(_ tool: EditingTool)
}

// MARK: - Editing Categories ve Tools
enum EditingCategory: CaseIterable {
    case smartAdjustments    // Akıllı Ayarlar
    case faceRetouching     // Yüz Düzenleme
    case aiEnhancement      // AI Geliştirme
    case creativeFilters    // Yaratıcı Filtreler
    
    var title: String {
        switch self {
        case .smartAdjustments: return "Akıllı Ayarlar"
        case .faceRetouching: return "Yüz Düzenleme"
        case .aiEnhancement: return "AI Geliştirme"
        case .creativeFilters: return "Filtreler"
        }
    }
    
    var icon: String {
        switch self {
        case .smartAdjustments: return "slider.horizontal.3"
        case .faceRetouching: return "face.smiling"
        case .aiEnhancement: return "brain.head.profile"
        case .creativeFilters: return "camera.filters"
        }
    }
    
    var color: UIColor {
        switch self {
        case .smartAdjustments: return .systemBlue
        case .faceRetouching: return .systemPink
        case .aiEnhancement: return .systemPurple
        case .creativeFilters: return .systemOrange
        }
    }
}

enum EditingTool {
    // Smart Adjustments
    case smartBrightness    // Parlaklık + Sıcaklık Kombine
    case smartContrast  // Kontrast + Keskinlik Kombine
    case softnessPlusSkin        // Yumuşaklık + Cilt Düzeltme
    
    // Face Retouching
    case blemishRemoval          // Leke Giderme
    case teethWhitening         // Diş Beyazlatma
    case teethEnlargement       // Diş Büyütme
    case faceContouring         // Yüz Kontur
    case darkCircleRemoval      // Göz Halkası
    case skinSmoothing          // Cilt Pürüzsüzleştirme
    case lipEnhancement         // Dudak Geliştirme
    case eyeEnlargement         // Göz Büyütme
    case eyeEnhancement         // Göz Geliştirme
    case faceSmoothing          // Yüz Yumuşatma
      
    // AI Enhancement
    case autoRetouch            // Otomatik Retouch
    case aiColorBalance         // AI Renk Dengesi
    case intelligentCrop        // Akıllı Kırpma
    
    var title: String {
        switch self {
        case .smartBrightness: return "Parlak & Sıcak"
        case .smartContrast: return "Net & Keskin"
        case .softnessPlusSkin: return "Yumuşak Cilt"
        case .blemishRemoval: return "Leke Gider"
        case .teethWhitening: return "Diş Beyazlat"
        case .teethEnlargement: return "Diş Büyüt"
        case .faceContouring: return "Yüz Kontur"
        case .darkCircleRemoval: return "Göz Halkası"
        case .skinSmoothing: return "Cilt Düzelt"
        case .lipEnhancement: return "Dudak+"
        case .eyeEnlargement: return "Göz Büyüt"
        case .autoRetouch: return "Oto Retouch"
        case .aiColorBalance: return "AI Renk"
        case .intelligentCrop: return "Akıllı Kırp"
        case .eyeEnhancement: return "Göz Geliştir"
        case .faceSmoothing: return "Yüz Yumuşat"
        }
    }
    
    var icon: String {
        switch self {
        case .smartBrightness: return "Parlak & Sıcak"
        case .smartContrast: return "Net & Keskin"
        case .softnessPlusSkin: return "sparkles"
        case .blemishRemoval: return "bandage.fill"
        case .teethWhitening: return "mouth.fill"
        case .teethEnlargement: return "plus.magnifyingglass"
        case .faceContouring: return "face.dashed.fill"
        case .darkCircleRemoval: return "eye.fill"
        case .skinSmoothing: return "wand.and.stars"
        case .lipEnhancement: return "heart.fill"
        case .eyeEnlargement: return "eye.circle.fill"
        case .autoRetouch: return "magic.wand.and.stars"
        case .aiColorBalance: return "paintpalette.fill"
        case .intelligentCrop: return "crop.rotate"
        case .eyeEnhancement: return "eye.circle.fill"
        case .faceSmoothing: return "face.smiling.fill"
        }
    }
}

// MARK: - Bubble Toolbar View
class BubbleToolbarView: UIView {
    
    // MARK: - Properties
    weak var delegate: BubbleToolbarDelegate?
    
    private var mainBubbles: [CategoryBubbleView] = []
    private var subBubbles: [ToolBubbleView] = []
    private var selectedCategory: EditingCategory?
    
    private let mainBubbleSize: CGFloat = 70
    private let subBubbleSize: CGFloat = 50
    private let spacing: CGFloat = 15
    
    // MARK: - Initializers
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupView()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupView()
    }
    
    // MARK: - Setup
    private func setupView() {
        backgroundColor = .clear
        createMainBubbles()
    }
    
    private func createMainBubbles() {
        let categories = EditingCategory.allCases
        
        for (index, category) in categories.enumerated() {
            let bubble = CategoryBubbleView(category: category, size: mainBubbleSize)
            bubble.delegate = self
            addSubview(bubble)
            mainBubbles.append(bubble)
            
            // Position bubbles horizontally
            bubble.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                bubble.centerYAnchor.constraint(equalTo: centerYAnchor),
                bubble.leadingAnchor.constraint(equalTo: leadingAnchor,
                                              constant: CGFloat(index) * (mainBubbleSize + spacing)),
                bubble.widthAnchor.constraint(equalToConstant: mainBubbleSize),
                bubble.heightAnchor.constraint(equalToConstant: mainBubbleSize)
            ])
        }
    }
    
    private func showSubBubblesFor(category: EditingCategory) {
        // Remove existing sub bubbles
        hideSubBubbles()
        
        let tools = getToolsFor(category: category)
        
        for (index, tool) in tools.enumerated() {
            let bubble = ToolBubbleView(tool: tool, size: subBubbleSize)
            bubble.delegate = self
            bubble.alpha = 0
            addSubview(bubble)
            subBubbles.append(bubble)
            
            // Position below main bubbles
            bubble.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                bubble.topAnchor.constraint(equalTo: centerYAnchor, constant: mainBubbleSize + 20),
                bubble.leadingAnchor.constraint(equalTo: leadingAnchor,
                                              constant: CGFloat(index) * (subBubbleSize + 10)),
                bubble.widthAnchor.constraint(equalToConstant: subBubbleSize),
                bubble.heightAnchor.constraint(equalToConstant: subBubbleSize)
            ])
            
            // Animate appearance
            UIView.animate(withDuration: 0.3, delay: Double(index) * 0.1,
                          usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5,
                          options: [], animations: {
                bubble.alpha = 1
                bubble.transform = CGAffineTransform(scaleX: 0.1, y: 0.1)
                bubble.transform = .identity
            })
        }
    }
    
    private func hideSubBubbles() {
        for bubble in subBubbles {
            bubble.removeFromSuperview()
        }
        subBubbles.removeAll()
    }
    
    private func getToolsFor(category: EditingCategory) -> [EditingTool] {
        switch category {
        case .smartAdjustments:
            return [.smartBrightness, .smartContrast, .softnessPlusSkin]
        case .faceRetouching:
            return [.blemishRemoval, .teethWhitening, .teethEnlargement,
                   .faceContouring, .darkCircleRemoval, .skinSmoothing,
                   .lipEnhancement, .eyeEnlargement]
        case .aiEnhancement:
            return [.autoRetouch, .aiColorBalance, .intelligentCrop]
        case .creativeFilters:
            return [] // Buraya filtre toolları eklenecek
        }
    }
}

// MARK: - Category Bubble Delegate
extension BubbleToolbarView: CategoryBubbleDelegate {
    func didTapCategory(_ category: EditingCategory) {
        if selectedCategory == category {
            // Same category tapped - hide sub bubbles
            hideSubBubbles()
            selectedCategory = nil
            
            // Reset all main bubbles
            for bubble in mainBubbles {
                bubble.setSelected(false)
            }
        } else {
            // New category selected
            selectedCategory = category
            showSubBubblesFor(category: category)
            
            // Update main bubble states
            for bubble in mainBubbles {
                bubble.setSelected(bubble.category == category)
            }
        }
    }
}

// MARK: - Tool Bubble Delegate
extension BubbleToolbarView: ToolBubbleDelegate {
    func didTapTool(_ tool: EditingTool) {
        delegate?.didSelectTool(tool)
        
        // Visual feedback
        let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
        impactFeedback.impactOccurred()
    }
}

// MARK: - Category Bubble View
protocol CategoryBubbleDelegate: AnyObject {
    func didTapCategory(_ category: EditingCategory)
}

class CategoryBubbleView: UIView {
    
    weak var delegate: CategoryBubbleDelegate?
    let category: EditingCategory
    private let size: CGFloat
    private var isSelected = false
    
    private lazy var iconImageView: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.tintColor = .white
        return imageView
    }()
    
    private lazy var titleLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 8, weight: .medium)
        label.textColor = .white
        label.textAlignment = .center
        label.numberOfLines = 2
        return label
    }()
    
    init(category: EditingCategory, size: CGFloat) {
        self.category = category
        self.size = size
        super.init(frame: CGRect(x: 0, y: 0, width: size, height: size))
        setupView()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setupView() {
        layer.cornerRadius = size / 2
        backgroundColor = category.color
        
        // Add shadow
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.3
        layer.shadowOffset = CGSize(width: 0, height: 2)
        layer.shadowRadius = 4
        
        // Add icon and title
        iconImageView.image = UIImage(systemName: category.icon)
        titleLabel.text = category.title
        
        addSubview(iconImageView)
        addSubview(titleLabel)
        
        iconImageView.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        
        NSLayoutConstraint.activate([
            iconImageView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconImageView.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -8),
            iconImageView.widthAnchor.constraint(equalToConstant: size * 0.4),
            iconImageView.heightAnchor.constraint(equalToConstant: size * 0.4),
            
            titleLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            titleLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            titleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 4),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -4)
        ])
        
        // Add tap gesture
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(bubbleTapped))
        addGestureRecognizer(tapGesture)
        isUserInteractionEnabled = true
    }
    
    @objc private func bubbleTapped() {
        delegate?.didTapCategory(category)
        
        // Bounce animation
        UIView.animate(withDuration: 0.1, animations: {
            self.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
        }) { _ in
            UIView.animate(withDuration: 0.1) {
                self.transform = .identity
            }
        }
    }
    
    func setSelected(_ selected: Bool) {
        isSelected = selected
        
        UIView.animate(withDuration: 0.3) {
            if selected {
                self.backgroundColor = self.category.color.withAlphaComponent(0.8)
                self.transform = CGAffineTransform(scaleX: 1.1, y: 1.1)
            } else {
                self.backgroundColor = self.category.color
                self.transform = .identity
            }
        }
    }
}

// MARK: - Tool Bubble View
protocol ToolBubbleDelegate: AnyObject {
    func didTapTool(_ tool: EditingTool)
}

class ToolBubbleView: UIView {
    
    weak var delegate: ToolBubbleDelegate?
    let tool: EditingTool
    private let size: CGFloat
    
    private lazy var iconImageView: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.tintColor = .white
        return imageView
    }()
    
    private lazy var titleLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 6, weight: .medium)
        label.textColor = .white
        label.textAlignment = .center
        label.numberOfLines = 1
        return label
    }()
    
    init(tool: EditingTool, size: CGFloat) {
        self.tool = tool
        self.size = size
        super.init(frame: CGRect(x: 0, y: 0, width: size, height: size))
        setupView()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    private func setupView() {
        layer.cornerRadius = size / 2
        backgroundColor = UIColor.systemGray
        
        // Add subtle shadow
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.2
        layer.shadowOffset = CGSize(width: 0, height: 1)
        layer.shadowRadius = 2
        
        // Add icon and title
        iconImageView.image = UIImage(systemName: tool.icon)
        titleLabel.text = tool.title
        
        addSubview(iconImageView)
        addSubview(titleLabel)
        
        iconImageView.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        
        NSLayoutConstraint.activate([
            iconImageView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconImageView.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -6),
            iconImageView.widthAnchor.constraint(equalToConstant: size * 0.4),
            iconImageView.heightAnchor.constraint(equalToConstant: size * 0.4),
            
            titleLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            titleLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
            titleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 2),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -2)
        ])
        
        // Add tap gesture
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(toolTapped))
        addGestureRecognizer(tapGesture)
        isUserInteractionEnabled = true
    }
    
    @objc private func toolTapped() {
        delegate?.didTapTool(tool)
        
        // Bounce animation
        UIView.animate(withDuration: 0.1, animations: {
            self.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
        }) { _ in
            UIView.animate(withDuration: 0.1) {
                self.transform = .identity
            }
        }
    }
}

