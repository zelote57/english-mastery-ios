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

struct TutorDiagnosticReport: Codable, Sendable {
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
        let output: String?
        let structuralValidation: String
        let error: String?
        let durationMilliseconds: Double
    }

    let schemaVersion: Int
    let commit: String
    let appVersion: String
    let deviceModel: String
    let osVersion: String
    let modelRevision: String
    let curriculumVersion: Int
    let curriculumSHA256: String
    let corpusSHA256: String
    let suiteSHA256: String
    let offlineConfirmedByUser: Bool
    let startedAt: String
    let suite: TutorDiagnosticSuite
    var results: [Result]
}

enum TutorDiagnosticError: LocalizedError {
    case missingResource(String)
    case invalidSuite(String)
    case incompatibleCheckpoint

    var errorDescription: String? {
        switch self {
        case .missingResource(let name): "No se encontró el recurso \(name)."
        case .invalidSuite(let detail): "Escenarios inválidos: \(detail)."
        case .incompatibleCheckpoint:
            "El informe guardado pertenece a otra compilación, currículo o corpus. Expórtalo antes de iniciar uno nuevo."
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
        let cases = seed.questions.map { question in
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
        let suite = TutorDiagnosticSuite(version: 1, cases: cases)
        try validate(suite)
        return suite
    }

    func validate(_ suite: TutorDiagnosticSuite) throws {
        guard suite.version == 1, suite.cases.count == seed.questions.count,
              Set(suite.cases.map(\.questionID)).count == suite.cases.count else {
            throw TutorDiagnosticError.invalidSuite("se necesita exactamente un caso único por pregunta del currículo")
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
            osVersion: ProcessInfo.processInfo.operatingSystemVersionString, modelRevision: TutorModelStore.revision,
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
        let end = min(current.results.count + limit, current.suite.cases.count)
        for index in current.results.count..<end {
            try Task.checkCancellation()
            let item = current.suite.cases[index]
            guard let question = seed.questions.first(where: { $0.id == item.questionID }),
                  let skill = seed.skills.first(where: { $0.id == question.skillId }),
                  let phase = seed.phases.first(where: { $0.id == skill.phaseId }) else {
                throw TutorDiagnosticError.invalidSuite("falta la habilidad o fase de \(item.questionID)")
            }
            let domainSkill = Skill(id: skill.id, skillCode: skill.skillCode, topic: skill.topic, phaseId: skill.phaseId)
            let capture = DiagnosticContext()
            let start = ProcessInfo.processInfo.systemUptime
            var output: String?
            var failure: String?
            var validation = "no evaluado"
            do {
                output = try await explain(
                    question, domainSkill, phase.level, item.answer, progress, { await capture.set($0) }
                )
                validation = "aceptado"
            } catch {
                if error is CancellationError || Task.isCancelled { throw CancellationError() }
                if let tutorError = error as? LocalTutor.TutorError, case .invalidOutput(let text) = tutorError {
                    output = text
                    validation = "rechazado"
                }
                failure = error.localizedDescription
            }
            try Task.checkCancellation()
            current.results.append(.init(
                questionID: question.id, skill: skill.skillCode, level: phase.level, questionType: question.questionType,
                prompt: question.prompt,
                correctAnswer: question.correctAnswer, answer: item.answer, origin: item.origin,
                context: await capture.chunks, output: output, structuralValidation: validation, error: failure,
                durationMilliseconds: (ProcessInfo.processInfo.systemUptime - start) * 1_000
            ))
            try save(current)
            await updated(current)
        }
        return current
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
