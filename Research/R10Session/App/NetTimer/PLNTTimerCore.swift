import Foundation

enum PLNTPhase: String, Codable { case work, rest, ready, finished, stopped }
enum PLNTTheme: String, Codable, CaseIterable { case system, light, dark }
enum PLNTSoundMode: String, Codable, CaseIterable { case beep, voice, off }
enum PLNTCue: String, Codable { case workStart, restStart, half, three, two, one, finish }
struct PLNTRoundPlan: Codable, Equatable { var work: Int = 30; var rest: Int = 15 }
struct PLNTSettings: Codable, Equatable {
    var rounds = 5; var work = 30; var rest = 15
    var advanced = false; var custom: [Int:PLNTRoundPlan] = [:]
    var sound: PLNTSoundMode = .beep; var duck = false; var notifications = true; var vibrate = false
    var initialReady = false; var finalRest = false; var language = "en-US"; var volume = 0.9
    // Optional additions keep Build 1 settings and session snapshots decodable.
    var appearance: PLNTTheme? = .dark
    var customAlerts: Bool? = false
    var workMessage: String? = ""; var restMessage: String? = ""; var finishMessage: String? = ""
    static let maxDuration = 7200
    var theme: PLNTTheme { appearance ?? .dark }
    func notificationText(_ cue: PLNTCue) -> String {
        let fallback: String; let custom: String?
        switch cue { case .workStart: fallback = "Work started"; custom = workMessage
        case .restStart: fallback = "Rest started"; custom = restMessage
        case .finish: fallback = "Session complete"; custom = finishMessage
        case .half: return "Halfway"; case .three: return "3"; case .two: return "2"; case .one: return "1" }
        let text = custom?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return customAlerts == true && !text.isEmpty ? String(text.prefix(200)) : fallback
    }
    func normalized() -> PLNTSettings {
        var s = self; s.rounds = min(100,max(1,rounds)); s.work = min(Self.maxDuration,max(3,work)); s.rest = min(Self.maxDuration,max(3,rest)); s.volume = min(1,max(0,volume.isFinite ? volume : 0.9))
        s.appearance = theme; s.customAlerts = customAlerts ?? false; s.custom = custom.filter { $0.key >= 0 && $0.key < 100 }.mapValues { PLNTRoundPlan(work: min(Self.maxDuration,max(3,$0.work)),rest:min(Self.maxDuration,max(3,$0.rest))) }; return s
    }
    var plan: [PLNTRoundPlan] { let s = normalized(); return (0..<s.rounds).map { s.advanced ? (s.custom[$0] ?? PLNTRoundPlan(work:s.work,rest:s.rest)) : PLNTRoundPlan(work:s.work,rest:s.rest) } }
}
struct PLNTWorkoutLog: Codable, Identifiable, Equatable {
    var id: UUID; var started: Date; var ended: Date; var work: Double; var rest: Double; var pause: Double; var ready: Double; var completed: Int; var planned: Int; var outcome: PLNTPhase
    func corrected(start: Date, workSeconds: Int, restSeconds: Int, completed: Int, planned: Int, finished: Bool) -> PLNTWorkoutLog? {
        guard (0...10_000_000).contains(workSeconds), (0...10_000_000).contains(restSeconds), (1...100).contains(planned), (0...planned).contains(completed), !finished || completed == planned else {return nil}
        var copy=self; copy.started=start; copy.work=Double(workSeconds); copy.rest=Double(restSeconds); copy.completed=completed; copy.planned=planned; copy.outcome=finished ? .finished : .stopped
        copy.ended=start.addingTimeInterval(copy.work+copy.rest+copy.pause+copy.ready); return copy
    }
}
struct PLNTScheduledCue { var at: Double; var cue: PLNTCue }
struct PLNTWorkout: Codable {
    let id: UUID; let started: Double; let settings: PLNTSettings; let plan: [PLNTRoundPlan]
    var phase: PLNTPhase; var round = 0; var completed = 0
    var phaseStarted: Double; var deadline: Double; var pausedAt: Double?; var ended: Double?
    var workElapsed = 0.0; var restElapsed = 0.0; var pausedElapsed = 0.0; var readyElapsed = 0.0
    var phaseDuration: Double? = nil
    var halfSent = false; var countdownSent: Set<Int> = []; var lastTick: Double
    init(settings: PLNTSettings, now: Double) {
        let s = settings.normalized(); self.settings=s; plan=s.plan; id=UUID(); started=now; phaseStarted=now; lastTick=now
        phase=s.initialReady ? .ready : .work; deadline=now+Double(s.initialReady ? 3 : s.plan[0].work); phaseDuration=deadline-now
    }
    var terminal: Bool { phase == .finished || phase == .stopped }
    var paused: Bool { pausedAt != nil }
    func remaining(_ now: Double) -> Double { terminal ? 0 : max(0,deadline-(pausedAt ?? now)) }
    func seconds(_ now: Double) -> Int { Int(ceil(remaining(now))) }
    func progress(_ now: Double) -> Double {
        guard !terminal else { return 0 }
        let base = phase == .ready ? 3 : phase == .work ? plan[round].work : plan[round].rest
        return min(1,max(0,remaining(now)/max(1,phaseDuration ?? max(Double(base),deadline-phaseStarted))))
    }
    var startCue: PLNTCue { phase == .work ? .workStart : .three }
    private mutating func account(until t: Double) {
        let dt=max(0,t-phaseStarted); switch phase { case .work: workElapsed += dt; case .rest: restElapsed += dt; case .ready: readyElapsed += dt; default: break }
        phaseStarted=t
    }
    private mutating func next(at t: Double) -> PLNTCue {
        account(until:t); halfSent=false; countdownSent=[]
        switch phase {
        case .ready: phase = .work; deadline=t+Double(plan[round].work); phaseDuration=deadline-t; return .workStart
        case .work:
            completed += 1
            if completed == plan.count && !settings.finalRest { phase = .finished; ended=t; deadline=t; return .finish }
            phase = .rest; deadline=t+Double(plan[round].rest); phaseDuration=deadline-t; return .restStart
        case .rest:
            if completed == plan.count { phase = .finished; ended=t; deadline=t; return .finish }
            round += 1; phase = .work; deadline=t+Double(plan[round].work); phaseDuration=deadline-t; return .workStart
        default: return .finish
        }
    }
    // Events crossed during a delayed wake are accounted for; only timely events are audible.
    mutating func tick(_ rawNow: Double, audible: Bool = true) -> [PLNTCue] {
        guard !terminal, !paused else { return [] }
        let now=max(lastTick,rawNow); var cues:[PLNTCue]=[]
        while !terminal && now >= deadline { let t=deadline; let c=next(at:t); if audible && now-t <= 0.75 { cues=[c] } }
        guard !terminal else { lastTick=now; return cues }
        let rem=seconds(now)
        if phase == .work && !halfSent && now >= deadline-Double(plan[round].work)/2 {
            halfSent=true; if audible && rem>3 && now-(deadline-Double(plan[round].work)/2)<=0.75 { cues.append(.half) }
        }
        if rem <= 3 && rem >= 1 {
            for i in rem...3 { countdownSent.insert(i) }
            // only emit if newly crossed, including the first ready tick
            let boundary=deadline-Double(rem)
            if audible && boundary > lastTick && now-boundary<=0.75 { cues.append(rem==3 ? .three : rem==2 ? .two : .one) }
        }
        lastTick=now; return cues
    }
    mutating func initialCue() -> [PLNTCue] { if phase == .ready || seconds(started)<=3 { countdownSent.insert(3); return [.three] }; return [.workStart] }
    mutating func skipRest(_ now: Double) -> [PLNTCue] {
        let oldPhase=phase, oldRound=round; var cues=tick(now)
        guard oldPhase == .rest, phase == .rest, oldRound == round, !paused, remaining(now)>3 else { return cues }
        deadline=now+3; countdownSent=[3]; lastTick=now; cues=[.three]; return cues
    }
    mutating func extendRest(_ now: Double) -> [PLNTCue] {
        let oldPhase=phase, oldRound=round; let cues=tick(now)
        guard oldPhase == .rest, phase == .rest, oldRound == round, !paused else { return cues }
        phaseDuration = (phaseDuration ?? max(Double(plan[round].rest),deadline-phaseStarted)) + 10; deadline += 10; countdownSent=[]; lastTick=now; return []
    }
    mutating func pause(_ now: Double) { _=tick(now,audible:false); guard !terminal,!paused else {return}; account(until:now); pausedAt=now }
    mutating func resume(_ now: Double) { guard let p=pausedAt else{return}; let delta=max(0,now-p); pausedElapsed += delta; deadline += delta; phaseStarted=now; lastTick=now; pausedAt=nil }
    mutating func stop(_ now: Double) { _=tick(now,audible:false); guard !terminal else{return}; if let p=pausedAt { pausedElapsed += max(0,now-p); pausedAt=nil } else {account(until:now)}; phase = .stopped; ended=now; deadline=now }
    var log: PLNTWorkoutLog? { guard let end=ended else{return nil}; return PLNTWorkoutLog(id:id,started:Date(timeIntervalSince1970:started),ended:Date(timeIntervalSince1970:end),work:workElapsed,rest:restElapsed,pause:pausedElapsed,ready:readyElapsed,completed:completed,planned:plan.count,outcome:phase) }
    func futureCues(_ now: Double, limit: Int = 60) -> [PLNTScheduledCue] {
        guard !terminal,!paused else{return []}; var copy=self; _=copy.tick(now,audible:false); var out:[PLNTScheduledCue]=[]
        while !copy.terminal && out.count<limit {
            if copy.phase == .work && !copy.halfSent { let t=copy.deadline-Double(copy.plan[copy.round].work)/2; if t>now && copy.deadline-t>3 {out.append(.init(at:t,cue:.half))} }
            for i in [3,2,1] { let t=copy.deadline-Double(i); if t>now && !copy.countdownSent.contains(i) {out.append(.init(at:t,cue:i==3 ? .three : i==2 ? .two : .one))} }
            let t=copy.deadline; let cue=copy.next(at:t); if t>now {out.append(.init(at:t,cue:cue))}
        }; return Array(out.sorted{$0.at<$1.at}.prefix(limit))
    }
}
