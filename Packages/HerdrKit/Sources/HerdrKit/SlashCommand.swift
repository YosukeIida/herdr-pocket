import Foundation

public struct SlashCommand: Identifiable, Equatable, Sendable {
    public let name: String
    public let text: String
    public let detail: String
    public let aliases: [String]
    public var id: String { text }
    public let insertion: String

    public init(name: String, detail: String, aliases: [String] = [], prefix: String = "/", space: Bool = true) {
        self.name = name
        self.text = prefix + name
        self.insertion = text + (space ? " " : "")
        self.detail = String(detail.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(200))
        self.aliases = aliases
    }

    public static let argv = ["claude", "-p", "--input-format", "stream-json", "--output-format", "stream-json",
                              "--verbose", "--no-session-persistence", "--strict-mcp-config", "--settings", #"{"disableAllHooks":true}"#]
    public static let input = Data((#"{"type":"control_request","request_id":"1","request":{"subtype":"initialize"}}"# + "\n").utf8)

    public static func parse(_ stdout: Data) -> [SlashCommand]? {
        struct Line: Decodable {
            let type: String
            let response: Response
            struct Response: Decodable { let response: Result }
            struct Result: Decodable { let commands: [Command] }
            struct Command: Decodable {
                let name: String
                let description, menuDescription: String?
                let aliases: [String]?
            }
        }
        let decoder = JSONDecoder()
        for line in stdout.split(separator: UInt8(ascii: "\n")) {
            guard let reply = try? decoder.decode(Line.self, from: line), reply.type == "control_response" else { continue }
            return reply.response.response.commands.compactMap { command in
                let name = command.name
                guard sendable(name), !name.hasPrefix("__") else { return nil }
                return SlashCommand(name: name, detail: command.menuDescription ?? command.description ?? "", aliases: command.aliases ?? [])
            }
        }
        return nil
    }

    public static let codexScript = #"""
import json, signal, subprocess, sys

def stop(*args):
    raise SystemExit(1)

signal.signal(signal.SIGTERM, stop)
signal.signal(signal.SIGALRM, stop)
with subprocess.Popen(["codex", "app-server"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL) as p:
    try:
        signal.alarm(15)
        for m in ({"id": 1, "method": "initialize", "params": {"clientInfo": {"name": "herdr-pocket", "version": "0"}}},
                  {"method": "initialized"},
                  {"id": 2, "method": "skills/list", "params": {"cwds": [sys.argv[1]]}}):
            p.stdin.write(json.dumps(m).encode() + b"\n")
        p.stdin.flush()
        for line in p.stdout:
            if json.loads(line).get("id") == 2:
                sys.stdout.buffer.write(line)
                break
    finally:
        signal.alarm(0)
        try:
            p.stdin.close()
            p.wait(1)
        except subprocess.TimeoutExpired:
            pass
        finally:
            if p.poll() is None:
                p.kill()
"""#

    public static func parseCodex(_ stdout: Data) -> [SlashCommand]? {
        guard let reply = try? JSONValue.parse(stdout), reply["id"].int == 2, reply["error"].isNull,
              let skills = reply["result"]["data"][0]["skills"].array else { return nil }
        return skills.compactMap { skill in
            guard skill["enabled"].bool == true, let name = skill["name"].string, sendable(name) else { return nil }
            let detail = skill["interface"]["shortDescription"].string ?? skill["description"].string ?? ""
            return SlashCommand(name: name, detail: detail, prefix: "$")
        }
    }

    public static func ompArgv(pid: Int) -> [String] {
        ["python3", "-I", "-c", #"""
\#(OmpTranscriptScript.agents)
import signal, tempfile

agent = next(iter(agents()), None)
if agent is None: sys.exit(1)
_, _, profile = agent
if profile: os.environ['OMP_PROFILE'] = profile
else: os.environ.pop('OMP_PROFILE', None)

signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
with tempfile.NamedTemporaryFile(mode='w', suffix='.yml') as config:
    config.write('startup: {checkUpdate: false}\nupdate: {auto: false}\nmarketplace: {autoUpdate: "off"}\n')
    config.flush()
    subprocess.run(['omp', '--mode', 'rpc', '--no-session', '--config', config.name], timeout=15, check=True)
"""#, String(pid)]
    }

    public static let ompInput = Data((#"{"id":"1","type":"get_available_commands"}"# + "\n").utf8)

    public static func parseOmp(_ stdout: Data) -> [SlashCommand]? {
        for line in stdout.split(separator: UInt8(ascii: "\n")) {
            guard let reply = try? JSONValue.parse(Data(line)), reply["type"].string == "response",
                  reply["id"].string == "1", reply["success"].bool != false,
                  let commands = reply["data"]["commands"].array else { continue }
            return commands.compactMap { command in
                guard let name = command["name"].string, sendable(name) else { return nil }
                return SlashCommand(name: name, detail: command["description"].string ?? "")
            }
        }
        return nil
    }

    public static let agyScript = #"""
import json, os, re, sys

def roots():
    folder = os.path.realpath(sys.argv[1])
    while True:
        for name in ('.agents', '.agent', '_agents', '_agent'):
            yield os.path.join(folder, name)
        if os.path.exists(os.path.join(folder, '.git')) or folder == '/': break
        folder = os.path.dirname(folder)
    yield os.path.expanduser('~/.gemini/config')

skills = {}
for root in roots():
    folder = os.path.join(root, 'skills')
    try: items = sorted(os.listdir(folder))
    except OSError: continue
    for item in items:
        path = os.path.join(folder, item, 'SKILL.md')
        if not os.path.isfile(path): continue
        try:
            with open(path, encoding='utf-8') as f: header = f.read(16384)
        except (OSError, UnicodeError): continue
        if not header.startswith('---\n'): continue
        front, end, _ = header[4:].partition('\n---')
        if not end: continue
        fields = {k: v.strip().strip("\"'") for k, v in re.findall(
            r'^(name|description|disable-slash-command):[ \t]*(.*(?:\n[ \t]+.*)*)', front, re.M)}
        name = fields.get('name')
        detail = re.sub(r'^[>|][-+]?\s*', '', fields.get('description', ''))
        if name and detail and name not in skills:
            skills[name] = None if fields.get('disable-slash-command', '').lower() == 'true' else ' '.join(detail.split())[:200]
print(json.dumps([[k, v] for k, v in skills.items() if v]))
"""#

    public static func parseAgy(_ stdout: Data) -> [SlashCommand]? {
        guard let skills = try? JSONDecoder().decode([[String]].self, from: stdout) else { return nil }
        var list: [SlashCommand] = [
            .init(name: "goal", detail: "Run until the specified goal is completely finished.", space: false),
            .init(name: "compact", detail: "Compact the conversation now (summarize history to free up the context window).", space: false),
            .init(name: "schedule", detail: "Run an instruction on a recurring schedule or as a one-time timer.", space: false),
            .init(name: "browser", detail: "Invoke a browser agent for web tasks.", space: false),
            .init(name: "plan", detail: "Plan carefully before executing a task.", space: false),
            .init(name: "grill-me", detail: "Interview me to align on a plan.", space: false),
            .init(name: "teamwork", detail: "Invoke a team of agents to autonomously tackle large projects.", space: false),
            .init(name: "learn", detail: "Reflect on recent successes or corrections to capture reusable skills or rules.", space: false),
            .init(name: "boost", detail: "Invoke the Boost multi-agent orchestrator for complex tasks.", space: false),
        ]
        let builtins = Set(list.map(\.name))
        for skill in skills where skill.count == 2 && sendable(skill[0]) && !builtins.contains(skill[0]) {
            list.append(SlashCommand(name: skill[0], detail: skill[1], space: false))
        }
        return list
    }

    public static let opencodeScript = #"""
import json, subprocess, sys, urllib.parse

query = '?location[directory]=' + urllib.parse.quote(sys.argv[1], safe='')
replies = []
for path in ('/api/command', '/api/skill'):
    reply = subprocess.run(['opencode', 'api', 'GET', path + query], stdout=subprocess.PIPE)
    if reply.returncode: sys.exit(1)
    items = json.loads(reply.stdout)['data']
    if not isinstance(items, list): sys.exit(1)
    replies.append([dict(name=item['name'], description=item.get('description')) for item in items])
print(json.dumps(replies))
"""#

    public static func parseOpencode(_ stdout: Data) -> [SlashCommand]? {
        struct Item: Decodable { let name: String; let description: String? }
        guard let replies = try? JSONDecoder().decode([[Item]].self, from: stdout), replies.count == 2 else { return nil }
        var list: [SlashCommand] = [
            .init(name: "new", detail: "Start a new session", space: false),
            .init(name: "clear", detail: "Close the current session and start a new one", space: false),
            .init(name: "compact", detail: "Summarize the conversation to free up context", space: false),
            .init(name: "copy", detail: "Copy the last reply on the host", space: false),
            .init(name: "reload", detail: "Reload the project configuration", space: false),
        ]
        var names = Set(list.map(\.name))
        for item in replies[0] where sendable(item.name) && names.insert(item.name).inserted {
            list.append(SlashCommand(name: item.name, detail: item.description ?? ""))
        }
        for item in replies[1] where sendable(item.name) {
            list.append(SlashCommand(name: item.name, detail: item.description ?? "", prefix: "$", space: false))
        }
        return list
    }

    private static func sendable(_ name: String) -> Bool {
        !name.isEmpty && name.unicodeScalars.allSatisfy {
            !$0.properties.isWhitespace && ![.control, .format].contains($0.properties.generalCategory)
        }
    }

    public static func query(_ draft: String) -> String? {
        guard draft.first == "/", !draft.contains(where: \.isWhitespace) else { return nil }
        return String(draft.dropFirst())
    }

    public static func matching(_ commands: [SlashCommand], query: String) -> [SlashCommand] {
        guard !query.isEmpty else { return commands }
        let q = query.lowercased()
        var prefixes = [SlashCommand](), words = [SlashCommand](), substrings = [SlashCommand]()
        for command in commands {
            let name = command.name.lowercased()
            if name.hasPrefix(q) || command.aliases.contains(where: { $0.lowercased().hasPrefix(q) }) {
                prefixes.append(command)
            } else if [":", "-", "_"].contains(where: { name.contains($0 + q) }) {
                words.append(command)
            } else if name.contains(q) {
                substrings.append(command)
            }
        }
        return prefixes + words + substrings
    }
}
