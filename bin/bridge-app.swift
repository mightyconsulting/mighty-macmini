// Claude Bridge: starts the Claude remote-control bridge, and nothing else.
//
// Why it exists: macOS gives a permission to the app that starts a program. Started directly, Claude is
// a new file with every version, so its permissions are lost with each update. Started by this app, they
// belong to the app, whose signature stays the same.
//
// It takes no instructions: the command below is fixed when it is built (by bridge-app), the environment is rebuilt from a
// short list, and it only starts a program signed by Anthropic. Run by anything but the bridge's launchd job, it exits.
//   --check   say whether it would work (Claude's signature, Full Disk Access); starts no bridge
//   --network say whether it can reach the local network. The first time, macOS asks the owner, and a restart with nobody there counts as a no
import Foundation
import Security

let home = getpwuid(getuid()).flatMap { String(validatingCString: $0.pointee.pw_dir) } ?? NSHomeDirectory()      // from the account itself, not from HOME, which whoever starts this app can change
let label = "com.mighty.bridge"      // bridge-app fills in these two for this Mini
let name = "mighty"
let claudeLink = home + "/.local/bin/claude"
let bridgeArgs = ["remote-control", "--name", name, "--spawn", "same-dir", "--capacity", "16"]
let anthropic = "identifier \"com.anthropic.claude-code\" and anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] exists and certificate leaf[field.1.2.840.113635.100.6.1.13] exists and certificate leaf[subject.OU] = Q6L2SF6YDW"

func say(_ s: String) { FileHandle.standardError.write("claude-bridge app: \(s)\n".data(using: .utf8)!) }
func fail(_ s: String) -> Never { say(s); exit(78) }

var requirement: SecRequirement?
guard SecRequirementCreateWithString(anthropic as CFString, [], &requirement) == errSecSuccess, let requirement else { fail("bad signing rule") }

func signedFile(_ path: String) -> Bool {
    var code: SecStaticCode?
    guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: path) as CFURL, [], &code) == errSecSuccess, let code else { return false }
    return SecStaticCodeCheckValidity(code, SecCSFlags(rawValue: kSecCSStrictValidate), requirement) == errSecSuccess
}
func signedProcess(_ pid: pid_t) -> Bool {
    var code: SecCode?
    guard SecCodeCopyGuestWithAttributes(nil, [kSecGuestAttributePid: pid] as CFDictionary, [], &code) == errSecSuccess, let code else { return false }
    return SecCodeCheckValidity(code, [], requirement) == errSecSuccess
}

/// Starts a program held still, so what is really running can be checked before it does anything.
func start(_ path: String, _ args: [String], input: String?, check: Bool) -> pid_t {
    var env = ["HOME": home, "USER": NSUserName(), "LOGNAME": NSUserName(), "SHELL": "/bin/zsh",
               "PATH": "\(home)/.local/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"]
    for k in ["TMPDIR", "SSH_AUTH_SOCK", "XPC_FLAGS", "XPC_SERVICE_NAME", "__CF_USER_TEXT_ENCODING"] {
        if let v = ProcessInfo.processInfo.environment[k] { env[k] = v }
    }
    var acts: posix_spawn_file_actions_t?; posix_spawn_file_actions_init(&acts)
    var p: [Int32] = [-1, -1]
    if input != nil {
        guard pipe(&p) == 0 else { fail("no pipe") }
        posix_spawn_file_actions_adddup2(&acts, p[0], 0)
        posix_spawn_file_actions_addclose(&acts, p[0]); posix_spawn_file_actions_addclose(&acts, p[1])
    }
    var attr: posix_spawnattr_t?; posix_spawnattr_init(&attr)
    var none = sigset_t(); sigemptyset(&none); posix_spawnattr_setsigmask(&attr, &none)
    var usual = sigset_t(); sigemptyset(&usual); for s in [SIGTERM, SIGINT, SIGHUP] { sigaddset(&usual, s) }
    posix_spawnattr_setsigdefault(&attr, &usual)
    posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_START_SUSPENDED | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF))
    var argv: [UnsafeMutablePointer<CChar>?] = ([path] + args).map { strdup($0) } + [nil]
    var envp: [UnsafeMutablePointer<CChar>?] = env.map { strdup("\($0)=\($1)") } + [nil]
    var pid: pid_t = 0
    let e = posix_spawn(&pid, path, &acts, &attr, &argv, &envp)
    guard e == 0 else { fail("could not start \(path): \(String(cString: strerror(e)))") }
    if check && !signedProcess(pid) { kill(pid, SIGKILL); fail("what started is not signed by Anthropic; stopped it") }
    if let input {
        close(p[0]); _ = input.withCString { write(p[1], $0, strlen($0)) }; close(p[1])
    }
    kill(pid, SIGCONT)
    return pid
}
func finish(_ pid: pid_t) -> Int32 {
    var st: Int32 = 0
    while waitpid(pid, &st, 0) == -1 && errno == EINTR {}
    return st & 0x7f == 0 ? (st >> 8) & 0xff : 128 + (st & 0x7f)
}

/// Only Full Disk Access can open this file, and macOS refuses without asking. Opened, never read.
let guarded = "/Library/Application Support/com.apple.TCC/TCC.db"      // not the one in the home folder: macOS 27 has none there
func fullDiskAccess() -> Bool { let f = open(guarded, O_RDONLY); if f >= 0 { close(f) }; return f >= 0 }

/// Asks who is on the local network, the way every Mac does (Bonjour). macOS refuses it until the owner allows this app, and asks them the first time.
func localNetwork() -> Bool {
    let s = socket(AF_INET, SOCK_DGRAM, 0); guard s >= 0 else { return false }; defer { close(s) }
    var to = sockaddr_in(); to.sin_len = UInt8(MemoryLayout<sockaddr_in>.size); to.sin_family = sa_family_t(AF_INET); to.sin_port = UInt16(5353).bigEndian; to.sin_addr.s_addr = inet_addr("224.0.0.251")
    let ask: [UInt8] = [0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 9] + Array("_services".utf8) + [7] + Array("_dns-sd".utf8) + [4] + Array("_udp".utf8) + [5] + Array("local".utf8) + [0, 0, 12, 0, 1]
    return withUnsafePointer(to: &to) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { sendto(s, ask, ask.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } } == ask.count
}

// Hold the real file, not the link: the link moves with each update.
guard let real = realpath(claudeLink, nil).map({ String(cString: $0) }) else { fail("Claude is not at \(claudeLink)") }
let args = Array(CommandLine.arguments.dropFirst())

if args == ["--check"] {
    let ok = signedFile(real)
    say("Claude \((real as NSString).lastPathComponent) signed by Anthropic: \(ok ? "yes" : "NO")")
    if ok { say("starts from this app: \(finish(start(real, ["--version"], input: "y\n", check: true)) == 0 ? "yes" : "NO")") }
    say("Full Disk Access: \(fullDiskAccess() ? "on" : "OFF")")
    say("programs it starts have it too: \(finish(start("/bin/dd", ["if=" + guarded, "of=/dev/null", "count=0", "status=none"], input: nil, check: false)) == 0 ? "yes" : "NO")")
    exit(0)
}
if args == ["--network"] { say("Local network: \(localNetwork() ? "on" : "OFF")"); exit(0) }
guard args.isEmpty, ProcessInfo.processInfo.environment["XPC_SERVICE_NAME"] == label, getppid() == 1 else {
    say("only the bridge's own launchd job can start this"); exit(0)
}
guard signedFile(real) else { fail("\(real) is not signed by Anthropic; not starting it") }
guard FileManager.default.changeCurrentDirectoryPath(home + "/code") else { fail("no ~/code") }
say("starting \((real as NSString).lastPathComponent), Full Disk Access \(fullDiskAccess() ? "on" : "OFF")")

// When launchd stops this app, Claude is told to stop, and this waits for it.
for s in [SIGTERM, SIGINT, SIGHUP] { signal(s, SIG_IGN) }
let child = start(real, bridgeArgs, input: "y\n", check: true)
let sources = [SIGTERM, SIGINT, SIGHUP].map { s -> DispatchSourceSignal in
    let d = DispatchSource.makeSignalSource(signal: s, queue: .global()); d.setEventHandler { kill(child, s) }; d.resume(); return d
}
let code = finish(child)
withExtendedLifetime(sources) {}
say("Claude ended (\(code))")
exit(code)
