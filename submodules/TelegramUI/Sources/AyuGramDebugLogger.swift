import Foundation

final class AyuGramDebugLogger {
    enum Checkpoint: String {
        case appLaunchStarted = "APP_LAUNCH_STARTED"
        case appGroupCheckStarted = "APP_GROUP_CHECK_STARTED"
        case appGroupCheckCompleted = "APP_GROUP_CHECK_COMPLETED"
        case accountManagerStarted = "ACCOUNT_MANAGER_STARTED"
        case applicationContextCreated = "APPLICATION_CONTEXT_CREATED"
        case rootControllerReady = "ROOT_CONTROLLER_READY"
        case windowVisible = "WINDOW_VISIBLE"
    }

    enum Failure: String {
        case bundleIdentifierUnavailable = "BUNDLE_IDENTIFIER_UNAVAILABLE"
        case appGroupConfigurationFailed = "APP_GROUP_CONFIGURATION_FAILED"
        case appGroupContainerUnavailable = "APP_GROUP_CONTAINER_UNAVAILABLE"
        case encryptionParametersInvalid = "ENCRYPTION_PARAMETERS_INVALID"
        case storageTestBufferAllocationFailed = "STORAGE_TEST_BUFFER_ALLOCATION_FAILED"
        case storageWriteTestFailed = "STORAGE_WRITE_TEST_FAILED"
        case windowUnavailable = "WINDOW_UNAVAILABLE"
    }

    private enum LoggerError: Error {
        case documentsDirectoryUnavailable
        case startupLogCreationFailed
        case invalidLogFile
    }

    private static let maximumLogFiles = 3
    private static let maximumFileSize: UInt64 = 2 * 1024 * 1024

    static let shared = AyuGramDebugLogger()

    private let lock = NSRecursiveLock()
    private let fileManager = FileManager.default
    private let timestampFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private var directoryURL: URL?
    private var logURL: URL?
    private var fileHandle: FileHandle?

    private init() {}

    func startNewLaunch() {
        self.lock.lock()
        defer { self.lock.unlock() }

        do {
            if let fileHandle = self.fileHandle {
                self.fileHandle = nil
                try fileHandle.close()
            }

            guard let documentsURL = self.fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else {
                throw LoggerError.documentsDirectoryUnavailable
            }

            let directoryURL = documentsURL.appendingPathComponent("AyuGramLogs", isDirectory: true)
            try self.fileManager.createDirectory(
                at: directoryURL,
                withIntermediateDirectories: true,
                attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
            )

            let logURL = directoryURL.appendingPathComponent("startup.log", isDirectory: false)
            try self.archiveExistingLog(at: logURL, in: directoryURL)
            try self.pruneOldLogs(in: directoryURL)

            self.directoryURL = directoryURL
            self.logURL = logURL
            self.fileHandle = try self.createLogFile(at: logURL)

            if NSGetUncaughtExceptionHandler() == nil {
                NSSetUncaughtExceptionHandler(ayuGramUncaughtExceptionHandler)
            }
        } catch {
            self.fileHandle = nil
            self.reportPersistenceFailure(error)
        }
    }

    func checkpoint(_ checkpoint: Checkpoint) {
        self.write(checkpoint.rawValue)
    }

    func recordFailure(_ failure: Failure, error: Error? = nil) {
        let errorDetails: String
        if let error {
            let nsError = error as NSError
            errorDetails = " type=\(String(reflecting: type(of: error))) code=\(nsError.code)"
        } else {
            errorDetails = ""
        }
        self.write("ERROR \(failure.rawValue)\(errorDetails)")
    }

    func recordUncaughtException() {
        self.write("UNCAUGHT_NS_EXCEPTION")
    }

    private func write(_ event: String) {
        self.lock.lock()
        defer { self.lock.unlock() }

        do {
            try self.writeLine(event)
        } catch {
            self.reportPersistenceFailure(error)
        }
    }

    private func writeLine(_ event: String) throws {
        guard let directoryURL = self.directoryURL, let logURL = self.logURL else {
            throw LoggerError.startupLogCreationFailed
        }

        let line = "\(self.timestampFormatter.string(from: Date())) \(event)\n"
        let data = Data(line.utf8)
        let currentSize = try self.fileSize(at: logURL)
        if currentSize + UInt64(data.count) > Self.maximumFileSize {
            try self.rotateCurrentLog(at: logURL, in: directoryURL)
        }

        guard let fileHandle = self.fileHandle else {
            throw LoggerError.startupLogCreationFailed
        }
        _ = try fileHandle.seekToEnd()
        try fileHandle.write(contentsOf: data)
        try fileHandle.synchronize()
    }

    private func rotateCurrentLog(at logURL: URL, in directoryURL: URL) throws {
        if let fileHandle = self.fileHandle {
            self.fileHandle = nil
            try fileHandle.close()
        }

        try self.archiveExistingLog(at: logURL, in: directoryURL)
        try self.pruneOldLogs(in: directoryURL)
        self.fileHandle = try self.createLogFile(at: logURL)
    }

    private func archiveExistingLog(at logURL: URL, in directoryURL: URL) throws {
        guard self.fileManager.fileExists(atPath: logURL.path) else {
            return
        }

        let attributes = try self.fileManager.attributesOfItem(atPath: logURL.path)
        guard attributes[.type] as? FileAttributeType == .typeRegular else {
            throw LoggerError.invalidLogFile
        }

        if try self.fileSize(at: logURL) > Self.maximumFileSize {
            try self.fileManager.removeItem(at: logURL)
            return
        }

        let timestamp = Int64(Date().timeIntervalSince1970 * 1000.0)
        var suffix = 0
        var archiveURL: URL
        repeat {
            let suffixString = suffix == 0 ? "" : "-\(suffix)"
            archiveURL = directoryURL.appendingPathComponent("startup-\(timestamp)\(suffixString).log")
            suffix += 1
        } while self.fileManager.fileExists(atPath: archiveURL.path)

        try self.fileManager.moveItem(at: logURL, to: archiveURL)
    }

    private func pruneOldLogs(in directoryURL: URL) throws {
        let logFiles = try self.fileManager.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ).filter {
            $0.lastPathComponent.hasPrefix("startup-") && $0.pathExtension == "log"
        }

        for logFile in logFiles {
            if try self.fileSize(at: logFile) > Self.maximumFileSize {
                try self.fileManager.removeItem(at: logFile)
            }
        }

        let remainingLogs = try self.fileManager.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ).filter {
            $0.lastPathComponent.hasPrefix("startup-") && $0.pathExtension == "log"
        }.sorted {
            $0.lastPathComponent > $1.lastPathComponent
        }

        for logFile in remainingLogs.dropFirst(Self.maximumLogFiles - 1) {
            try self.fileManager.removeItem(at: logFile)
        }
    }

    private func createLogFile(at url: URL) throws -> FileHandle {
        let created = self.fileManager.createFile(
            atPath: url.path,
            contents: Data(),
            attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
        )
        guard created else {
            throw LoggerError.startupLogCreationFailed
        }
        return try FileHandle(forWritingTo: url)
    }

    private func fileSize(at url: URL) throws -> UInt64 {
        let attributes = try self.fileManager.attributesOfItem(atPath: url.path)
        guard let size = attributes[.size] as? NSNumber else {
            throw LoggerError.invalidLogFile
        }
        return size.uint64Value
    }

    private func reportPersistenceFailure(_ error: Error) {
        let nsError = error as NSError
        NSLog(
            "[AyuGramDebugLogger] LOGGER_PERSISTENCE_FAILED (type=%@ code=%ld)",
            String(reflecting: type(of: error)),
            nsError.code
        )
    }
}

private func ayuGramUncaughtExceptionHandler(_ exception: NSException) {
    _ = exception
    AyuGramDebugLogger.shared.recordUncaughtException()
}
