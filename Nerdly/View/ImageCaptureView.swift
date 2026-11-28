//
//  ImageCaptureView.swift
//  Nerdly
//
//  Created by Fort on 21/05/2025.
//

import SwiftUI
import AVFoundation
import Photos

struct ImageCaptureView: View {
    let noteService: NoteService
    let onCancel: () -> Void
    let onSave: (UUID) -> Void
    
    @StateObject private var cameraManager = CameraManager()
    @State private var isProcessing = false
    @State private var capturedImage: UIImage?
    @State private var extractedText = ""
    @State private var showingPreview = false
    @State private var showingPermissionAlert = false
    @State private var showingImagePicker = false
    @State private var noteTitle = ""
    @State private var noteDescription = ""
    @State private var showingError = false
    @State private var errorMessage = ""
    @State private var showingProcessingView = false
    
    let userId = supabase.auth.currentUser?.id
    
    var body: some View {
        NavigationStack {
            ZStack {
                AppColors.thirdColor.ignoresSafeArea()
                
                if showingPreview {
                    previewContent
                } else {
                    cameraContent
                }
                
                if isProcessing {
                    processingOverlay
                }
            }
            .navigationBarHidden(true)
            .onAppear {
                setupCamera()
            }
            .onDisappear {
                cameraManager.stopSession()
            }
            .sheet(isPresented: $showingImagePicker) {
                ImagePicker(image: $capturedImage, sourceType: .photoLibrary) { image in
                    if let image = image {
                        processImage(image)
                    }
                }
            }
            .alert("Camera Permission Required", isPresented: $showingPermissionAlert) {
                Button("Settings") {
                    if let settingsUrl = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(settingsUrl)
                    }
                }
                Button("Cancel", role: .cancel) {
                    onCancel()
                }
            } message: {
                Text("Please enable camera access in Settings to capture images.")
            }
            .alert("Error", isPresented: $showingError) {
                Button("OK") { }
            } message: {
                Text(errorMessage)
            }
        }
    }
    
    @ViewBuilder
    private var cameraContent: some View {
        ZStack {
            // Camera Preview
            CameraPreview(cameraManager: cameraManager)
                .ignoresSafeArea()
            
            // Camera UI Overlay
            VStack {
                // Top Controls
                HStack {
                    Button(action: onCancel) {
                        Image(systemName: "xmark")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                            .background(Color.black.opacity(0.3))
                            .clipShape(Circle())
                    }
                    
                    Spacer()
                    
                    Text("Capture Image")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)
                    
                    Spacer()
                    
                    Button(action: {
                        showingImagePicker = true
                    }) {
                        Image(systemName: "photo.on.rectangle")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                            .background(Color.black.opacity(0.3))
                            .clipShape(Circle())
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 50)
                
                Spacer()
                
                // Instructions
                VStack(spacing: 8) {
                    Text("Position text within the frame")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.white)
                    
                    Text("Make sure text is clear and well-lit")
                        .font(.system(size: 14))
                        .foregroundColor(.white.opacity(0.8))
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(Color.black.opacity(0.3))
                .cornerRadius(12)
                .padding(.horizontal, 40)
                
                Spacer()
                
                // Bottom Controls
                HStack(spacing: 40) {
                    Button(action: {
                        cameraManager.switchCamera()
                    }) {
                        Image(systemName: "arrow.triangle.2.circlepath.camera")
                            .font(.system(size: 24))
                            .foregroundColor(.white)
                            .frame(width: 50, height: 50)
                            .background(Color.black.opacity(0.3))
                            .clipShape(Circle())
                    }
                    
                    // Capture Button
                    Button(action: captureImage) {
                        ZStack {
                            Circle()
                                .fill(Color.white)
                                .frame(width: 80, height: 80)
                            
                            Circle()
                                .fill(AppColors.primaryColor)
                                .frame(width: 65, height: 65)
                        }
                    }
                    
                    Button(action: {
                        cameraManager.toggleFlash()
                    }) {
                        Image(systemName: cameraManager.isFlashOn ? "bolt.fill" : "bolt.slash.fill")
                            .font(.system(size: 24))
                            .foregroundColor(cameraManager.isFlashOn ? .yellow : .white)
                            .frame(width: 50, height: 50)
                            .background(Color.black.opacity(0.3))
                            .clipShape(Circle())
                    }
                }
                .padding(.bottom, 50)
            }
        }
    }
    
    @ViewBuilder
    private var previewContent: some View {
        ScrollView {
            VStack(spacing: 20) {
                // Header
                HStack {
                    Button(action: {
                        showingPreview = false
                        capturedImage = nil
                        extractedText = ""
                    }) {
                        Image(systemName: "arrow.left")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(AppColors.primaryColor)
                    }
                    
                    Text("Review & Edit")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(AppColors.textColor)
                    
                    Spacer()
                    
                    Button(action: onCancel) {
                        Image(systemName: "xmark")
                            .font(.system(size: 18))
                            .foregroundColor(AppColors.primaryColor.opacity(0.8))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                
                // Captured Image
                if let image = capturedImage {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxHeight: 200)
                        .cornerRadius(12)
                        .padding(.horizontal, 20)
                }
                
                // Form Fields
                VStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Note Title")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(AppColors.textColor)
                        
                        TextField("Enter note title", text: $noteTitle)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                            .font(.system(size: 16))
                    }
                    
//                    VStack(alignment: .leading, spacing: 8) {
//                        Text("Description (Optional)")
//                            .font(.system(size: 16, weight: .semibold))
//                            .foregroundColor(AppColors.textColor)
                        
//                        TextField("Add a description", text: $noteDescription, axis: .vertical)
//                            .textFieldStyle(RoundedBorderTextFieldStyle())
//                            .font(.system(size: 16))
//                            .lineLimit(3...6)
//                    }
                    
//                    VStack(alignment: .leading, spacing: 8) {
//                        Text("Extracted Text")
//                            .font(.system(size: 16, weight: .semibold))
//                            .foregroundColor(AppColors.textColor)
//                        
//                        TextEditor(text: $extractedText)
//                            .frame(minHeight: 120)
//                            .padding(8)
//                            .background(Color.white)
//                            .cornerRadius(8)
//                            .overlay(
//                                RoundedRectangle(cornerRadius: 8)
//                                    .stroke(Color.gray.opacity(0.3), lineWidth: 1)
//                            )
//                            .font(.system(size: 15))
//                    }
                }
                .padding(.horizontal, 20)
                
                // Save Button
                Button(action: showProcessingView) {
                    HStack {
                        Image(systemName: "checkmark")
                            .font(.system(size: 16, weight: .semibold))
                        
                        Text("Create Note")
                            .font(.system(size: 18, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(AppColors.primaryColor)
                    .cornerRadius(12)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
                .disabled(noteTitle.isEmpty || extractedText.isEmpty)
                .opacity(noteTitle.isEmpty || extractedText.isEmpty ? 0.6 : 1.0)
            }
        }.fullScreenCover(isPresented: $showingProcessingView) {
               let response = extractedText
                NoteProcessingView(
                    request: createProcessingRequest(with: response),
                    userId: userId!,
                    onComplete: { @MainActor noteId in
                        showingProcessingView = false
                        onSave(noteId) // Call onSave without parameter since it expects () -> Void
                    },
                    onCancel: { @MainActor in
                        showingProcessingView = false
                    }
                )
            
        }
        .background(AppColors.thirdColor)
    }
    
    
    private func showProcessingView() {

        showingProcessingView = true
    }
    
    private func createProcessingRequest(with response: String) -> NoteProcessingRequest {
//        let tagArray = tags.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        
        return NoteProcessingRequest(
            title: noteTitle,
            originalContent: response,
            noteType: .image,
//            tags: tagArray,
            iconName: "camera",
            colorHex: "#007AFF",
            sourceUrl: ""
//            transcriptData: response
//            folderId: folderId
        )
    }
    
    @ViewBuilder
    private var processingOverlay: some View {
        ZStack {
            Color.black.opacity(0.6)
                .ignoresSafeArea()
            
            VStack(spacing: 20) {
                ProgressView()
                    .scaleEffect(1.5)
                    .tint(.white)
                
                Text("Processing image...")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white)
            }
            .padding(30)
            .background(Color.black.opacity(0.8))
            .cornerRadius(16)
        }
    }
    
    private func setupCamera() {
        cameraManager.checkPermissions { granted in
            if !granted {
                showingPermissionAlert = true
            }
        }
    }
    
    private func captureImage() {
        cameraManager.capturePhoto { image in
            if let image = image {
                processImage(image)
            }
        }
    }
    
    private func processImage(_ image: UIImage) {
        capturedImage = image
        isProcessing = true
        
        // Convert image to data
        guard let imageData = image.jpegData(compressionQuality: 0.8) else {
            errorMessage = "Failed to process image"
            showingError = true
            isProcessing = false
            return
        }
        
        // Upload to backend for OCR
        uploadImageForOCR(imageData: imageData)
    }
    
    private func uploadImageForOCR(imageData: Data) {
        Task {
            do {
                let data = try await AppsAPI.upload("nerdly/ocr", field: "image", filename: "image.jpg", mimeType: "image/jpeg", data: imageData, timeout: 120)
                let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
                let text = (json?["text"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                await MainActor.run {
                    isProcessing = false
                    if text.isEmpty {
                        errorMessage = "No text found in this photo. Try a clearer, closer shot."
                        showingError = true
                    } else {
                        extractedText = text
                        showingPreview = true
                    }
                }
            } catch {
                await MainActor.run {
                    isProcessing = false
                    errorMessage = error.localizedDescription
                    showingError = true
                }
            }
        }
    }
    
}



// MARK: - Camera Manager
class CameraManager: NSObject, ObservableObject {
    @Published var isFlashOn = false
    
    var captureSession: AVCaptureSession?
    private var videoDeviceInput: AVCaptureDeviceInput?
    private var photoOutput: AVCapturePhotoOutput?
    private var currentCameraPosition: AVCaptureDevice.Position = .back
    private var photoCaptureCompletion: ((UIImage?) -> Void)?
    
    override init() {
        super.init()
        setupSession()
    }
    
    func checkPermissions(completion: @escaping (Bool) -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            completion(true)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    completion(granted)
                }
            }
        case .denied, .restricted:
            completion(false)
        @unknown default:
            completion(false)
        }
    }
    
    private func setupSession() {
        captureSession = AVCaptureSession()
        guard let captureSession = captureSession else { return }
        
        captureSession.beginConfiguration()
        captureSession.sessionPreset = .photo
        
        // Add video input
        guard let videoDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: currentCameraPosition),
              let videoDeviceInput = try? AVCaptureDeviceInput(device: videoDevice),
              captureSession.canAddInput(videoDeviceInput) else {
            captureSession.commitConfiguration()
            return
        }
        
        captureSession.addInput(videoDeviceInput)
        self.videoDeviceInput = videoDeviceInput
        
        // Add photo output
        photoOutput = AVCapturePhotoOutput()
        guard let photoOutput = photoOutput,
              captureSession.canAddOutput(photoOutput) else {
            captureSession.commitConfiguration()
            return
        }
        
        captureSession.addOutput(photoOutput)
        captureSession.commitConfiguration()
        
        DispatchQueue.global(qos: .background).async {
            captureSession.startRunning()
        }
    }
    
    func capturePhoto(completion: @escaping (UIImage?) -> Void) {
        guard let photoOutput = photoOutput else {
            completion(nil)
            return
        }
        
        photoCaptureCompletion = completion
        
        let settings = AVCapturePhotoSettings()
        if isFlashOn && videoDeviceInput?.device.hasFlash == true {
            settings.flashMode = .on
        } else {
            settings.flashMode = .off
        }
        
        photoOutput.capturePhoto(with: settings, delegate: self)
    }
    
    func switchCamera() {
        currentCameraPosition = currentCameraPosition == .back ? .front : .back
        
        guard let captureSession = captureSession,
              let videoDeviceInput = videoDeviceInput else { return }
        
        captureSession.beginConfiguration()
        captureSession.removeInput(videoDeviceInput)
        
        guard let videoDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: currentCameraPosition),
              let newVideoDeviceInput = try? AVCaptureDeviceInput(device: videoDevice),
              captureSession.canAddInput(newVideoDeviceInput) else {
            captureSession.addInput(videoDeviceInput) // Re-add the original input
            captureSession.commitConfiguration()
            return
        }
        
        captureSession.addInput(newVideoDeviceInput)
        self.videoDeviceInput = newVideoDeviceInput
        captureSession.commitConfiguration()
    }
    
    func toggleFlash() {
        isFlashOn.toggle()
    }
    
    func stopSession() {
        captureSession?.stopRunning()
    }
}

// MARK: - AVCapturePhotoCaptureDelegate
extension CameraManager: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        defer { photoCaptureCompletion = nil }
        
        guard error == nil,
              let imageData = photo.fileDataRepresentation(),
              let image = UIImage(data: imageData) else {
            photoCaptureCompletion?(nil)
            return
        }
        
        photoCaptureCompletion?(image)
    }
}

// MARK: - Camera Preview
struct CameraPreview: UIViewRepresentable {
    let cameraManager: CameraManager
    
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        
        guard let captureSession = cameraManager.captureSession else {
            return view
        }
        
        let previewLayer = AVCaptureVideoPreviewLayer(session: captureSession)
        previewLayer.videoGravity = .resizeAspectFill
        view.layer.addSublayer(previewLayer)
        
        DispatchQueue.main.async {
            previewLayer.frame = view.bounds
        }
        
        return view
    }
    
    func updateUIView(_ uiView: UIView, context: Context) {
        if let previewLayer = uiView.layer.sublayers?.first as? AVCaptureVideoPreviewLayer {
            DispatchQueue.main.async {
                previewLayer.frame = uiView.bounds
            }
        }
    }
}

// MARK: - Image Picker
struct ImagePicker: UIViewControllerRepresentable {
    @Binding var image: UIImage?
    let sourceType: UIImagePickerController.SourceType
    let completion: (UIImage?) -> Void
    
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = sourceType
        picker.delegate = context.coordinator
        return picker
    }
    
    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: ImagePicker
        
        init(_ parent: ImagePicker) {
            self.parent = parent
        }
        
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            let image = info[.originalImage] as? UIImage
            parent.image = image
            parent.completion(image)
            picker.dismiss(animated: true)
        }
        
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.completion(nil)
            picker.dismiss(animated: true)
        }
    }
}
