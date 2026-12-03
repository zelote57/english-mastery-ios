#if RAG_DIAGNOSTICS
import CryptoKit
import Darwin
import Foundation

struct TutorDiagnosticSuite: Codable, Sendable {
    struct Scenario: Codable, Sendable {
        let questionID: UUID
        let answer: String
        let origin: String
    }

    let version: Int
    let cases: [Scenario]
}

struct TutorDiagnosticSeed: Decodable, Sendable {
    struct SeedSkill: Decodable, Sendable {
        let id: UUID
        let skillCode: String
        let topic: String
        let phaseId: UUID
    }
    struct SeedPhase: Decodable, Sendable {
        let id: UUID
        let level: PhaseLevel
    }
    let version: Int
    let phases: [SeedPhase]
    let skills: [SeedSkill]
    let questions: [Question]
}

struct TutorCooling {
    private(set) var nominalSeconds = 0

    mutating func observe(_ state: ProcessInfo.ThermalState, elapsed: Int) -> Bool {
        nominalSeconds = state == .nominal ? nominalSeconds + elapsed : 0
        return nominalSeconds >= 30
    }
}

struct TutorDiagnosticReport: Codable, Sendable {
    struct Measurement: Codable, Sendable {
        let questionID: UUID
        let startedAt: String
        var sampledAt: String
        var stage: String?
        var thermalState: String
        var highestThermalState: String
        var residentBytes: UInt64?
        var maximumResidentBytes: UInt64?
        var sampleCount: Int
        let memoryMethod: String
    }

    struct Result: Codable, Sendable {
        let questionID: UUID
        let skill: String
        let level: PhaseLevel
        let questionType: QuestionType
        let prompt: String
        let correctAnswer: String
        let answer: String
        let origin: String
        let context: [KnowledgeChunk]
        let effectiveContext: String?
        let output: String?
        let structuralValidation: String
        let error: String?
        let durationMilliseconds: Double
        let measurement: Measurement?
    }

    let schemaVersion: Int
    let commit: String
    let appVersion: String
    let deviceModel: String
    let osVersion: String
    let physicalMemoryBytes: UInt64?
    let modelRevision: String
    let curriculumVersion: Int
    let curriculumSHA256: String
    let corpusSHA256: String
    let suiteSHA256: String
    let offlineConfirmedByUser: Bool
    let startedAt: String
    let suite: TutorDiagnosticSuite
    var results: [Result]
    var inProgress: Measurement?
}

enum TutorDiagnosticError: LocalizedError {
    case missingResource(String)
    case invalidSuite(String)
    case incompatibleCheckpoint
    case thermalPressure

    var errorDescription: String? {
        switch self {
        case .missingResource(let name): "No se encontró el recurso \(name)."
        case .invalidSuite(let detail): "Escenarios inválidos: \(detail)."
        case .incompatibleCheckpoint:
            "El informe guardado pertenece a otra compilación, currículo o corpus. Expórtalo antes de iniciar uno nuevo."
        case .thermalPressure:
            "La prueba se pausó por presión térmica. Cierra la app y deja enfriar el dispositivo antes de continuar."
        }
    }
}

actor TutorDiagnosticRunner {
    private let seed: TutorDiagnosticSeed
    private let curriculumHash: String
    private let corpusHash: String
    private let commit: String
    private let appVersion: String
    private let checkpoint: URL

    init(bundle: Bundle = .main, checkpoint: URL? = nil) throws {
        guard let seedURL = bundle.url(forResource: "seed-curriculum", withExtension: "json") else {
            throw TutorDiagnosticError.missingResource("currículo")
        }
        let data = try Data(contentsOf: seedURL)
        seed = try JSONDecoder().decode(TutorDiagnosticSeed.self, from: data)
        curriculumHash = Self.hash(data)
        guard let root = bundle.url(forResource: "knowledge-base", withExtension: nil) else {
            throw TutorDiagnosticError.missingResource("materiales")
        }
        _ = try KnowledgeCorpus.load(root: root)
        let manifest = try Data(contentsOf: root.appendingPathComponent("manifest.json"))
        let entries = try JSONDecoder().decode([KnowledgeCorpus.Entry].self, from: manifest)
        var digest = SHA256()
        digest.update(data: manifest)
        for path in Set(entries.map(\.path)).sorted() {
            digest.update(data: Data(path.utf8))
            digest.update(data: try Data(contentsOf: root.appendingPathComponent(path)))
        }
        corpusHash = digest.finalize().map { String(format: "%02x", $0) }.joined()
        commit = bundle.object(forInfoDictionaryKey: "RAGBuildCommit") as? String ?? "unavailable"
        appVersion = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unavailable"
        self.checkpoint = checkpoint ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("tutor-diagnostic.json")
    }

    func defaultSuite() throws -> TutorDiagnosticSuite {
        let benchmark = Dictionary(uniqueKeysWithValues: RAGBenchmark.cases.map { ($0.questionID.lowercased(), $0.wrong) })
        let allCases = seed.questions.map { question in
            let benchmarkAnswer = benchmark[question.id.uuidString.lowercased()]
            if let answer = benchmarkAnswer {
                return TutorDiagnosticSuite.Scenario(questionID: question.id, answer: answer, origin: "benchmark")
            }
            if let answer = question.distractors.first {
                return TutorDiagnosticSuite.Scenario(questionID: question.id, answer: answer, origin: "distractor")
            }
            let words = question.correctAnswer.split(separator: " ").map(String.init)
            if question.questionType == .reorder, words.count > 1 {
                var swapped = words
                swapped.swapAt(0, 1)
                let answer = swapped.joined(separator: " ")
                if ScoringEngine.grade(answer: answer, for: question).pointsEarned == 0 {
                    return TutorDiagnosticSuite.Scenario(questionID: question.id, answer: answer, origin: "orden automático")
                }
            }
            let answer = "x" + question.correctAnswer
            return TutorDiagnosticSuite.Scenario(questionID: question.id, answer: answer, origin: "error tipográfico automático")
        }
        let questions = Dictionary(uniqueKeysWithValues: seed.questions.map { ($0.id, $0) })
        let types: [QuestionType] = [.fillBlank, .translation, .reorder, .multipleChoice]
        var cases: [TutorDiagnosticSuite.Scenario] = []
        for (index, skill) in seed.skills.enumerated() {
            let candidates = allCases.filter { questions[$0.questionID]?.skillId == skill.id }
            guard let first = candidates.first(where: { $0.origin == "benchmark" }) ?? candidates.first,
                  let second = candidates.first(where: {
                      $0.questionID != first.questionID && questions[$0.questionID]?.questionType == types[index % types.count]
                  }) ?? candidates.first(where: { $0.questionID != first.questionID }) else {
                throw TutorDiagnosticError.invalidSuite("faltan casos para \(skill.skillCode)")
            }
            cases.append(contentsOf: [first, second])
        }
        let suite = TutorDiagnosticSuite(version: 1, cases: cases)
        try validate(suite)
        return suite
    }

    func validate(_ suite: TutorDiagnosticSuite) throws {
        guard suite.version == 1, !suite.cases.isEmpty, suite.cases.count <= seed.questions.count,
              Set(suite.cases.map(\.questionID)).count == suite.cases.count else {
            throw TutorDiagnosticError.invalidSuite("se necesitan casos únicos de preguntas del currículo")
        }
        let questions = Dictionary(uniqueKeysWithValues: seed.questions.map { ($0.id, $0) })
        for item in suite.cases {
            guard let question = questions[item.questionID],
                  !item.answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  item.answer.count <= 2_000, item.origin.count <= 100,
                  ScoringEngine.grade(answer: item.answer, for: question).pointsEarned == 0 else {
                throw TutorDiagnosticError.invalidSuite("respuesta no válida o aceptada para \(item.questionID)")
            }
        }
    }

    func pilotSuite() throws -> TutorDiagnosticSuite {
        let full = try defaultSuite()
        let pilotSkills = Set(seed.skills.filter {
            ["A2_ADV-01", "B1_INT-03", "B2_INIT-01"].contains($0.skillCode)
        }.map(\.id))
        let questionSkills = Dictionary(uniqueKeysWithValues: seed.questions.map { ($0.id, $0.skillId) })
        let suite = TutorDiagnosticSuite(version: 1, cases: full.cases.filter {
            questionSkills[$0.questionID].map { pilotSkills.contains($0) } ?? false
        })
        guard pilotSkills.count == 3, suite.cases.count == 6 else {
            throw TutorDiagnosticError.invalidSuite("faltan casos del piloto")
        }
        try validate(suite)
        return suite
    }

    func load() throws -> TutorDiagnosticReport? {
        guard FileManager.default.fileExists(atPath: checkpoint.path) else { return nil }
        return try JSONDecoder().decode(TutorDiagnosticReport.self, from: Data(contentsOf: checkpoint))
    }

    func start(suite: TutorDiagnosticSuite) throws -> TutorDiagnosticReport {
        try validate(suite)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        var info = utsname()
        let device: String
        if uname(&info) == 0 {
            let capacity = MemoryLayout.size(ofValue: info.machine)
            device = withUnsafePointer(to: &info.machine) {
                $0.withMemoryRebound(to: CChar.self, capacity: capacity) { String(cString: $0) }
            }
        } else {
            device = "unavailable"
        }
        let report = TutorDiagnosticReport(
            schemaVersion: 1, commit: commit, appVersion: appVersion, deviceModel: device,
            osVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            physicalMemoryBytes: ProcessInfo.processInfo.physicalMemory,
            modelRevision: TutorModelStore.revision,
            curriculumVersion: seed.version, curriculumSHA256: curriculumHash, corpusSHA256: corpusHash,
            suiteSHA256: Self.hash(try encoder.encode(suite)), offlineConfirmedByUser: true,
            startedAt: ISO8601DateFormatter().string(from: Date()), suite: suite, results: []
        )
        try save(report)
        return report
    }

    func runBatch(
        report: TutorDiagnosticReport, limit: Int,
        explain: @Sendable (Question, Skill, PhaseLevel, String, @Sendable (TutorStage) async -> Void,
                            @Sendable ([KnowledgeChunk]) async -> Void) async throws -> String,
        progress: @escaping @Sendable (TutorStage) async -> Void,
        updated: @Sendable (TutorDiagnosticReport) async -> Void
    ) async throws -> TutorDiagnosticReport {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard limit > 0, report.schemaVersion == 1, report.offlineConfirmedByUser,
              report.suiteSHA256 == Self.hash(try encoder.encode(report.suite)),
              report.commit == commit, report.curriculumSHA256 == curriculumHash,
              report.corpusSHA256 == corpusHash, report.modelRevision == TutorModelStore.revision else {
            throw TutorDiagnosticError.incompatibleCheckpoint
        }
        try validate(report.suite)
        guard report.results.count <= report.suite.cases.count,
              zip(report.results, report.suite.cases).allSatisfy({ $0.0.questionID == $0.1.questionID }) else {
            throw TutorDiagnosticError.invalidSuite("el informe guardado está incompleto o alterado")
        }
        var current = report
        let end = min(current.results.count + min(limit, 6), current.suite.cases.count)
        for index in current.results.count..<end {
            try Task.checkCancellation()
            guard !Self.shouldPause(for: ProcessInfo.processInfo.thermalState) else {
                throw TutorDiagnosticError.thermalPressure
            }
            let item = current.suite.cases[index]
            guard let question = seed.questions.first(where: { $0.id == item.questionID }),
                  let skill = seed.skills.first(where: { $0.id == question.skillId }),
                  let phase = seed.phases.first(where: { $0.id == skill.phaseId }) else {
                throw TutorDiagnosticError.invalidSuite("falta la habilidad o fase de \(item.questionID)")
            }
            let domainSkill = Skill(id: skill.id, skillCode: skill.skillCode, topic: skill.topic, phaseId: skill.phaseId)
            let capture = DiagnosticContext()
            let start = ProcessInfo.processInfo.systemUptime
            let timestamp = ISO8601DateFormatter().string(from: Date())
            let thermal = Self.thermalName(ProcessInfo.processInfo.thermalState)
            current.inProgress = .init(
                questionID: question.id, startedAt: timestamp, sampledAt: timestamp,
                stage: TutorStage.checking.rawValue,
                thermalState: thermal, highestThermalState: thermal,
                residentBytes: Self.residentBytes(), maximumResidentBytes: nil, sampleCount: 0,
                memoryMethod: "mach_task_basic_info resident_size; sampled bytes"
            )
            try save(current)
            try sampleInFlight()
            guard let saved = try load() else { throw TutorDiagnosticError.missingResource("informe guardado") }
            current = saved
            await updated(current)
            var output: String?
            var failure: String?
            var validation = "no evaluado"
            do {
                output = try await explain(
                    question, domainSkill, phase.level, item.answer,
                    { stage in
                        try? await self.sampleInFlight(stage: stage.rawValue)
                        await progress(stage)
                    },
                    { await capture.set($0) }
                )
                validation = "aceptado"
            } catch {
                if error is CancellationError || Task.isCancelled { throw CancellationError() }
                if let tutorError = error as? LocalTutor.TutorError, case .invalidOutput(let text, _) = tutorError {
                    output = text
                    validation = "rechazado"
                }
                failure = error.localizedDescription
            }
            try Task.checkCancellation()
            let chunks = await capture.chunks
            try sampleInFlight()
            let measurement = try load()?.inProgress
            guard measurement?.questionID == question.id else {
                throw TutorDiagnosticError.invalidSuite("no se pudo recuperar la medición del caso")
            }
            current.results.append(.init(
                questionID: question.id, skill: skill.skillCode, level: phase.level, questionType: question.questionType,
                prompt: question.prompt,
                correctAnswer: question.correctAnswer, answer: item.answer, origin: item.origin,
                context: chunks,
                effectiveContext: output == nil ? nil : LocalTutor.focusedContext(
                    from: chunks, hasVerifiedRule: QuestionFeedback.rule(for: question.id) != nil
                ),
                output: output, structuralValidation: validation, error: failure,
                durationMilliseconds: (ProcessInfo.processInfo.systemUptime - start) * 1_000,
                measurement: measurement
            ))
            current.inProgress = nil
            try save(current)
            await updated(current)
        }
        return current
    }

    func sampleInFlight(stage: String? = nil) throws {
        guard var report = try load(), var measurement = report.inProgress else { return }
        let resident = Self.residentBytes()
        measurement.sampledAt = ISO8601DateFormatter().string(from: Date())
        if let stage {
            measurement.stage = stage
        }
        measurement.thermalState = Self.thermalName(ProcessInfo.processInfo.thermalState)
        if Self.thermalRank(measurement.thermalState) > Self.thermalRank(measurement.highestThermalState) {
            measurement.highestThermalState = measurement.thermalState
        }
        measurement.residentBytes = resident
        if let resident {
            measurement.maximumResidentBytes = max(measurement.maximumResidentBytes ?? 0, resident)
        }
        measurement.sampleCount += 1
        report.inProgress = measurement
        try save(report)
    }

    nonisolated static func shouldPause(for state: ProcessInfo.ThermalState) -> Bool {
        switch state {
        case .nominal, .fair: false
        case .serious, .critical: true
        @unknown default: true
        }
    }

    private static func thermalName(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: "nominal"
        case .fair: "fair"
        case .serious: "serious"
        case .critical: "critical"
        @unknown default: "unknown"
        }
    }

    private static func thermalRank(_ state: String) -> Int {
        switch state {
        case "nominal": 0
        case "fair": 1
        case "serious": 2
        case "critical": 3
        default: 4
        }
    }

    private static func residentBytes() -> UInt64? {
        var info = mach_task_basic_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? info.resident_size : nil
    }

    private func save(_ report: TutorDiagnosticReport) throws {
        try FileManager.default.createDirectory(at: checkpoint.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(report).write(to: checkpoint, options: .atomic)
    }

    private static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

private actor DiagnosticContext {
    private(set) var chunks: [KnowledgeChunk] = []
    func set(_ chunks: [KnowledgeChunk]) { self.chunks = chunks }
}
#endif
