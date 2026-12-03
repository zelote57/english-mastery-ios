import SwiftUI

struct TutorModelSetupView: View {
    let manager: TutorModelManager
    let onContinue: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ScrollView {
        VStack(spacing: 20) {
            Image(systemName: "brain.head.profile")
                .font(.largeTitle)
                .foregroundStyle(LearningStyle.primary(colorScheme))
            Text("Tutor de IA sin conexión").font(.title2.bold())
            Text("Descarga opcional: Llama 3.2 3B de Hugging Face, aproximadamente 1,8 GB. Una vez instalado, genera explicaciones en tu dispositivo sin internet. También puedes usar la app sin el modelo.")
                .multilineTextAlignment(.center)
            if let supportError = LocalTutor.deviceSupportError() {
                Text(supportError)
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
            }
            switch manager.status {
            case .checking:
                ProgressView("Comprobando el modelo...")
            case .downloading(let progress):
                ProgressView("Descargando el modelo: \(Int(progress * 100)) %", value: progress)
                Text("Mantén la app abierta. Si iOS interrumpe la descarga, tendrás que iniciarla de nuevo.")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                Button("Cancelar descarga") { manager.cancelDownload() }
            case .verifying:
                ProgressView("Verificando los archivos descargados...")
                Button("Cancelar descarga") { manager.cancelDownload() }
            case .ready:
                Label("Tutor de IA instalado", systemImage: "checkmark.circle")
                Button("Continuar", action: onContinue).buttonStyle(LearningButtonStyle())
            case .notInstalled:
                downloadButtons
            case .failed(let message):
                Text(message).foregroundStyle(.red)
                downloadButtons
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        }
        .learningScreen()
        .task { await manager.refresh() }
    }

    private var downloadButtons: some View {
        VStack(spacing: 12) {
            Button("Descargar tutor de IA") {
                manager.startDownload()
            }
            .buttonStyle(LearningButtonStyle())
            .disabled(LocalTutor.deviceSupportError() != nil)
            Button("Continuar sin IA", action: onContinue)
                .buttonStyle(LearningButtonStyle(secondary: true))
        }
    }
}
