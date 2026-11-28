import Foundation
import SQLite3

nonisolated enum AreaError: Error { case database(String), invalidGeometry, invalidBundle }

/// A small SQLite wrapper for the offline area pack. Each handle belongs to one reader, such as `PlaceTagger`.
///
/// A read-only handle opens the file as immutable, so SQLite takes no file locks on it at all. The pack
/// ships in the app bundle and never changes, and `PlaceTagger` keeps it open for the life of the app.
/// A plain read-only handle takes a shared lock for every read and can keep it while a statement is
/// left part-way through, and iOS kills an app that is still holding a file lock when it's suspended
/// (crash reports say `RUNNINGBOARD 0xdead10cc`).
nonisolated final class AreaDatabase {
    private var handle: OpaquePointer?
    init(_ url: URL, writable: Bool = false) throws {
        let flags = writable ? SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE : SQLITE_OPEN_READONLY | SQLITE_OPEN_URI
        guard sqlite3_open_v2(writable ? url.path : Self.immutableURI(url), &handle, flags, nil) == SQLITE_OK else {
            let message = String(cString: sqlite3_errmsg(handle))
            sqlite3_close(handle)
            handle = nil
            throw AreaError.database(message)
        }
        sqlite3_busy_timeout(handle, 5000)
    }
    deinit { sqlite3_close(handle) }

    /// `file:///path?immutable=1`, with the path escaped for a URI.
    static func immutableURI(_ url: URL) -> String {
        var components = URLComponents()
        components.path = url.standardizedFileURL.path
        // URLComponents leaves "?" and "#" alone in a path, but SQLite would read them as the query.
        let path = components.percentEncodedPath
            .replacingOccurrences(of: "?", with: "%3F")
            .replacingOccurrences(of: "#", with: "%23")
        return "file://" + path + "?immutable=1"
    }

    func exec(_ sql: String) throws {
        guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else { throw error }
    }
    private var error: AreaError { .database(String(cString: sqlite3_errmsg(handle))) }
    func statement(_ sql: String) throws -> AreaStatement {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { throw error }
        return AreaStatement(stmt, owner: self)
    }

    func transaction<T>(_ body: () throws -> T) throws -> T {
        try exec("BEGIN IMMEDIATE")
        do {
            let result = try body()
            try exec("COMMIT")
            return result
        } catch {
            try? exec("ROLLBACK")
            throw error
        }
    }
}

nonisolated final class AreaStatement {
    private let pointer: OpaquePointer
    private let owner: AreaDatabase
    init(_ pointer: OpaquePointer, owner: AreaDatabase) {
        self.pointer = pointer
        self.owner = owner
    }
    deinit { sqlite3_finalize(pointer) }
    func reset() { sqlite3_reset(pointer); sqlite3_clear_bindings(pointer) }
    func bind(_ value: Double, _ index: Int32) { sqlite3_bind_double(pointer, index, value) }
    func bind(_ value: Int, _ index: Int32) { sqlite3_bind_int64(pointer, index, Int64(value)) }
    func bind(_ value: String, _ index: Int32) {
        sqlite3_bind_text(pointer, index, value, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
    }
    func bind(_ value: Data, _ index: Int32) {
        _ = value.withUnsafeBytes { bytes in
            sqlite3_bind_blob(pointer, index, bytes.baseAddress, Int32(bytes.count), unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        }
    }
    func step() throws -> Bool {
        switch sqlite3_step(pointer) {
        case SQLITE_ROW: true
        case SQLITE_DONE: false
        default: throw AreaError.database(String(cString: sqlite3_errmsg(sqlite3_db_handle(pointer))))
        }
    }
    func text(_ i: Int32) -> String { sqlite3_column_text(pointer, i).map { String(cString: $0) } ?? "" }
    func integer(_ i: Int32) -> Int { Int(sqlite3_column_int64(pointer, i)) }
    func blob(_ i: Int32) -> Data {
        guard let bytes = sqlite3_column_blob(pointer, i) else { return Data() }
        return Data(bytes: bytes, count: Int(sqlite3_column_bytes(pointer, i)))
    }
}
