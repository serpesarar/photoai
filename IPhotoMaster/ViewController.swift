//
//  ViewController.swift
//  Ana uygulama - Akıllı Slider sistemi ile güncellenmiş
//

import UIKit
import SnapKit
import Photos

class ViewController: UIViewController {
    
    // MARK: - UI Elements
    private let mainImageView = UIImageView()
    private let toolbarView = UIView()
    
    // MARK: - Properties
    private var selectedImage: UIImage?
    private var editedImage: UIImage?
    
    // MARK: - Lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        setupBackground()
        setupImageView()
        setupToolbar()
        requestPhotoPermission()
    }
    
    // MARK: - Setup Methods
    private func setupBackground() {
        view.backgroundColor = UIColor.systemGray6
    }
    
    private func setupImageView() {
        // Image view configuration
        mainImageView.backgroundColor = UIColor.systemBackground
        mainImageView.contentMode = .scaleAspectFit
        mainImageView.layer.cornerRadius = 12
        mainImageView.clipsToBounds = true
        mainImageView.isUserInteractionEnabled = true
        
        // Default image
        mainImageView.image = UIImage(systemName: "photo.on.rectangle.angled")
        mainImageView.tintColor = UIColor.systemGray3
        
        // Tap gesture
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(selectPhoto))
        mainImageView.addGestureRecognizer(tapGesture)
        
        view.addSubview(mainImageView)
        
        // Constraints
        mainImageView.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(20)
            make.leading.trailing.equalToSuperview().inset(20)
            make.height.equalTo(400)
        }
    }
    
    private func setupToolbar() {
        toolbarView.backgroundColor = UIColor.systemBackground
        toolbarView.layer.cornerRadius = 20
        toolbarView.layer.shadowColor = UIColor.black.cgColor
        toolbarView.layer.shadowOpacity = 0.1
        toolbarView.layer.shadowOffset = CGSize(width: 0, height: -2)
        toolbarView.layer.shadowRadius = 8
        
        view.addSubview(toolbarView)
        
        // Create buttons
        let button1 = createButton(title: "Ayarlar", icon: "slider.horizontal.3", tag: 0)
        let button2 = createButton(title: "Yüz", icon: "face.smiling", tag: 1)
        let button3 = createButton(title: "AI", icon: "brain.head.profile", tag: 2)
        let button4 = createButton(title: "Filtre", icon: "camera.filters", tag: 3)
        
        let stackView = UIStackView(arrangedSubviews: [button1, button2, button3, button4])
        stackView.axis = .horizontal
        stackView.distribution = .fillEqually
        stackView.spacing = 20
        
        toolbarView.addSubview(stackView)
        
        // Toolbar constraints
        toolbarView.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview().inset(20)
            make.bottom.equalTo(view.safeAreaLayoutGuide).inset(20)
            make.height.equalTo(100)
        }
        
        // StackView constraints
        stackView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.leading.trailing.equalToSuperview().inset(20)
            make.height.equalTo(60)
        }
    }
    
    private func createButton(title: String, icon: String, tag: Int) -> UIView {
        let containerView = UIView()
        
        let button = UIButton(type: .system)
        button.backgroundColor = UIColor(red: 1.0, green: 0.4, blue: 0.3, alpha: 0.1)
        button.layer.cornerRadius = 20
        button.setImage(UIImage(systemName: icon), for: .normal)
        button.tintColor = UIColor(red: 0.9, green: 0.3, blue: 0.2, alpha: 0.8)
        button.tag = tag
        button.addTarget(self, action: #selector(toolButtonTapped(_:)), for: .touchUpInside)
        
        let label = UILabel()
        label.text = title
        label.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        label.textColor = UIColor(red: 0.8, green: 0.3, blue: 0.2, alpha: 0.9)
        label.textAlignment = .center
        
        containerView.addSubview(button)
        containerView.addSubview(label)
        
        button.snp.makeConstraints { make in
            make.top.centerX.equalToSuperview()
            make.size.equalTo(40)
        }
        
        label.snp.makeConstraints { make in
            make.top.equalTo(button.snp.bottom).offset(4)
            make.centerX.equalToSuperview()
            make.bottom.equalToSuperview()
        }
        
        return containerView
    }
    
    // MARK: - Actions
    @objc private func selectPhoto() {
        // Photo permission check
        let status = PHPhotoLibrary.authorizationStatus()
        
        if status == .denied || status == .restricted {
            showAlert(title: "İzin Gerekli", message: "Fotoğraf erişimi için Ayarlar'dan izin verin")
            return
        }
        
        let imagePicker = UIImagePickerController()
        imagePicker.delegate = self
        imagePicker.sourceType = .photoLibrary
        imagePicker.modalPresentationStyle = .fullScreen
        
        present(imagePicker, animated: true)
    }
    
    @objc private func toolButtonTapped(_ sender: UIButton) {
        guard let currentImage = editedImage ?? selectedImage else {
            showAlert(title: "Uyarı", message: "Önce bir fotoğraf seçin")
            return
        }
        
        switch sender.tag {
        case 0: // Ayarlar - Akıllı Slider
            openSmartSliders(with: currentImage)
        case 1: // Yüz düzenleme
            openFaceEditingTools(with: currentImage)
        case 2: // AI
            showAlert(title: "AI Özellikler", message: "AI özellikler yakında gelecek!")
        case 3: // Filtre
            showAlert(title: "Filtreler", message: "Ek filtreler yakında gelecek!")
        default:
            break
        }
    }
    
    private func openSmartSliders(with image: UIImage) {
        let smartSliderVC = SmartSliderViewController()
        smartSliderVC.configure(with: image)
        smartSliderVC.modalPresentationStyle = .fullScreen
        
        smartSliderVC.onImageProcessed = { [weak self] processedImage in
            self?.editedImage = processedImage
            self?.mainImageView.image = processedImage
            self?.mainImageView.contentMode = .scaleAspectFill
        }
        
        present(smartSliderVC, animated: true)
    }
    
    private func openFaceEditingTools(with image: UIImage) {
        let faceEditingVC = FaceEditingViewController()
        faceEditingVC.configure(with: image)
        faceEditingVC.modalPresentationStyle = .fullScreen
        
        faceEditingVC.onImageProcessed = { [weak self] processedImage in
            self?.editedImage = processedImage
            self?.mainImageView.image = processedImage
            self?.mainImageView.contentMode = .scaleAspectFill
        }
        
        present(faceEditingVC, animated: true)
    }
    private func requestPhotoPermission() {
        PHPhotoLibrary.requestAuthorization { status in
            DispatchQueue.main.async {
                print("Photo permission: \(status.rawValue)")
                switch status {
                case .authorized, .limited:
                    print("Photo access granted")
                case .denied:
                    print("Photo access denied")
                    self.showAlert(title: "İzin Reddedildi", message: "Ayarlar'dan fotoğraf erişimini açın")
                default:
                    break
                }
            }
        }
    }
    
    private func showAlert(title: String, message: String) {
        DispatchQueue.main.async {
            let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Tamam", style: .default))
            self.present(alert, animated: true)
        }
    }
}

// MARK: - UIImagePickerControllerDelegate
extension ViewController: UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    
    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
        
        picker.dismiss(animated: true) { [weak self] in
            if let image = info[.originalImage] as? UIImage {
                DispatchQueue.main.async {
                    self?.selectedImage = image
                    self?.editedImage = nil // Reset edited image
                    self?.mainImageView.image = image
                    self?.mainImageView.contentMode = .scaleAspectFill
                    print("Fotoğraf seçildi!")
                }
            }
        }
    }
}
