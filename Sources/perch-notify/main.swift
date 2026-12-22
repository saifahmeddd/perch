// Called by Claude Code, Codex or your shell. Passes one short sentence to Perch and gets out of the way:
// it always succeeds, so it can never block an agent or answer a question for you.

import Foundation
import PerchCore

/// The programs above this one, nearest first.
func parents() -> [Int32] {
    var found: [Int32] = []
    var pid = getppid()
    while pid > 1, found.count < 32 {
        found.append(pid)
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { break }
        pid = Int32(info.pbi_ppid)
    }
    return found
}

func tell(_ title: String?) {
    guard let title, let message = try? JSONEncoder().encode(Signal(title: title, parents: parents())) else { return }
    send(message, to: socketPath)
}

let words = Array(CommandLine.arguments.dropFirst())
switch words.first {
case "zsh":
    let me = (Bundle.main.executablePath ?? CommandLine.arguments[0]).replacingOccurrences(of: "'", with: "'\\''")
    print("""
    zmodload zsh/datetime
    autoload -Uz add-zsh-hook
    _perch_before() { _perch_line=$1; _perch_start=$EPOCHSECONDS }
    _perch_after() {
      local code=$?
      if [[ -n $_perch_start ]] && (( EPOCHSECONDS - _perch_start >= 30 )); then
        '\(me)' command $code $(( EPOCHSECONDS - _perch_start )) "$_perch_line" &!
      fi
      unset _perch_start
    }
    add-zsh-hook preexec _perch_before
    add-zsh-hook precmd _perch_after
    """)
case "command" where words.count == 4:
    tell(commandTitle(words[3], status: Int(words[1]) ?? 0, seconds: Int(words[2]) ?? 0))
case nil:
    let event = isatty(0) == 0 ? FileHandle.standardInput.readDataToEndOfFile() : Data()
    tell(agentTitle(event: event))
    // Codex wants JSON back when it stops. For a question, silence means "ask the person".
    if String(decoding: event, as: UTF8.self).contains("\"Stop\"") { print("{}") }
default:
    break
}
exit(0)
