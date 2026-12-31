import SwiftUI
import AVFoundation
import UserNotifications
import UIKit

@MainActor final class PLNTAudioCues: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    private let speech=AVSpeechSynthesizer(); private var player: AVAudioPlayer?; private var generation=0; private var ownsAudioSession=false
    override init() { super.init(); speech.delegate=self; speech.usesApplicationAudioSession=true }
    func cancel() { generation += 1; speech.stopSpeaking(at:.immediate); player?.stop(); player=nil; if ownsAudioSession { try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation); ownsAudioSession=false } }
    private func deactivate(_ token:Int) { guard token==generation else{return}; if ownsAudioSession { try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation); ownsAudioSession=false } }
    func play(_ cue:PLNTCue, settings:PLNTSettings) {
        cancel(); if settings.vibrate { UIImpactFeedbackGenerator(style:.medium).impactOccurred() }; guard settings.sound != .off else{return}
        let session=AVAudioSession.sharedInstance(); let token=generation
        do { try session.setCategory(.playback,mode:.default,options:settings.duck ? [.mixWithOthers,.duckOthers] : [.mixWithOthers]); try session.setActive(true); ownsAudioSession=true
            if settings.sound == .voice, let voice=AVSpeechSynthesisVoice(language:settings.language) {
                let vi=settings.language.hasPrefix("vi"); let words:[PLNTCue:String]=[.workStart:"Go",.restStart:vi ? "Nghỉ" : "Rest",.half:vi ? "Một nửa" : "Halfway",.three:vi ? "Ba" : "Three",.two:vi ? "Hai" : "Two",.one:vi ? "Một" : "One",.finish:vi ? "Hoàn thành" : "Workout complete"]
                let u=AVSpeechUtterance(string:words[cue] ?? ""); u.voice=voice; u.rate=0.52; u.volume=Float(settings.volume); speech.speak(u)
            } else if let url=Bundle.main.url(forResource:"plnt_"+cue.rawValue,withExtension:"wav") { player=try AVAudioPlayer(contentsOf:url); player?.delegate=self; player?.volume=Float(settings.volume); player?.play() }
            else { deactivate(token) }
            // Failsafe for route interruptions / missing delegate callback, token protects newer cues.
            DispatchQueue.main.asyncAfter(deadline:.now()+4) { [weak self] in self?.deactivate(token) }
        } catch { deactivate(token) }
    }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { Task { @MainActor [weak self] in guard let self, !self.speech.isSpeaking else{return}; if self.player?.isPlaying != true {self.deactivate(self.generation)} } }
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { Task { @MainActor [weak self] in guard let self, self.player === player else{return}; self.deactivate(self.generation) } }
}
@MainActor final class PLNTModel: ObservableObject {
    @Published var settings:PLNTSettings { didSet { if let d=try? JSONEncoder().encode(settings){UserDefaults.standard.set(d,forKey:"pl.nettimer.settings.v1")} } }
    @Published var workout:PLNTWorkout?; @Published var logs:[PLNTWorkoutLog]=[]; @Published var now=Date().timeIntervalSince1970
    @Published var warning=""; @Published var recovered=false
    @Published private(set) var banner: String?
    private var bannerTask: Task<Void,Never>?
    let audio=PLNTAudioCues(); private let center=UNUserNotificationCenter.current(); private var notificationTask:Task<Void,Never>?
    private var active=true; private var lastSave=0.0
    private var screenVisible=false; private var ownsAwake=false
    func releaseScreenAwake() { screenVisible=false; bannerTask?.cancel(); banner=nil; if ownsAwake { UIApplication.shared.isIdleTimerDisabled=false; ownsAwake=false } }
    func refreshScreenAwake() { screenVisible=true; syncAwake() }
    private func syncAwake() { let wanted=screenVisible && active && running && workout?.paused==false; if wanted && !UIApplication.shared.isIdleTimerDisabled { UIApplication.shared.isIdleTimerDisabled=true; ownsAwake=true }; if !wanted && ownsAwake { UIApplication.shared.isIdleTimerDisabled=false; ownsAwake=false } }
    private let logURL:URL; private let snapshotURL:URL
    init() {
        let folder=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("PLNetTimer",isDirectory:true)
        try? FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        logURL=folder.appendingPathComponent("history-v1.json"); snapshotURL=folder.appendingPathComponent("session-v1.json")
        settings=(UserDefaults.standard.data(forKey:"pl.nettimer.settings.v1").flatMap{try? JSONDecoder().decode(PLNTSettings.self,from:$0)} ?? PLNTSettings()).normalized()
        if FileManager.default.fileExists(atPath:logURL.path) { do { logs=try JSONDecoder().decode([PLNTWorkoutLog].self,from:Data(contentsOf:logURL)) } catch { warning="History cannot be read. Existing file preserved." } }
        if let d=try? Data(contentsOf:snapshotURL), let w=try? JSONDecoder().decode(PLNTWorkout.self,from:d) { workout=w; recovered = !w.terminal; if w.terminal {commit(w)} else {var x=w; if !x.paused {x.pause(max(x.lastTick,x.phaseStarted))}; workout=x; saveSnapshot()} }
    }
    var running:Bool { workout.map{!$0.terminal} ?? false }
    func saveSnapshot() { guard let w=workout else{return}; do {try JSONEncoder().encode(w).write(to:snapshotURL,options:.atomic)} catch {warning="Session could not be saved."} }
    private func commit(_ w:PLNTWorkout) {
        guard let log=w.log else{return}; if logs.contains(where:{$0.id==log.id}) {try? FileManager.default.removeItem(at:snapshotURL);return}
        // Never overwrite an unreadable history file.
        if FileManager.default.fileExists(atPath:logURL.path), (try? JSONDecoder().decode([PLNTWorkoutLog].self,from:Data(contentsOf:logURL))) == nil {warning="History file unreadable; session retained for recovery.";saveSnapshot();return}
        var next=logs; next.append(log); do {try JSONEncoder().encode(next).write(to:logURL,options:.atomic); logs=next; try? FileManager.default.removeItem(at:snapshotURL)} catch { warning="History save failed; session retained.";saveSnapshot() }
    }
    func updateLog(_ log: PLNTWorkoutLog)->Bool { guard !running, let i=logs.firstIndex(where:{$0.id==log.id}) else{return false}; var next=logs; next[i]=log; return writeHistory(next) }
    func deleteLog(_ id: UUID) { guard !running else{return}; if writeHistory(logs.filter{$0.id != id}), workout?.id == id {workout=nil; try? FileManager.default.removeItem(at:snapshotURL)} }
    @discardableResult private func writeHistory(_ next:[PLNTWorkoutLog])->Bool {
        do { if FileManager.default.fileExists(atPath:logURL.path) {_ = try JSONDecoder().decode([PLNTWorkoutLog].self,from:Data(contentsOf:logURL))}; try JSONEncoder().encode(next).write(to:logURL,options:.atomic); logs=next; return true } catch {warning="History update failed; original preserved."; return false}
    }
    func previewAlert(_ cue:PLNTCue) { showBanner(cue,settings:settings,force:true) }
    private func showBanner(_ cue:PLNTCue,settings:PLNTSettings,force:Bool=false) {
        guard screenVisible, force || (settings.notifications && settings.customAlerts == true), [.workStart,.restStart,.finish].contains(cue) else{return}
        bannerTask?.cancel(); banner=settings.notificationText(cue)
        bannerTask=Task { try? await Task.sleep(nanoseconds:3_000_000_000); if !Task.isCancelled { banner=nil } }
    }
    private func apply(_ w:PLNTWorkout, cues:[PLNTCue]) { workout=w; syncAwake(); if active, let c=cues.last {audio.play(c,settings:w.settings); if !w.terminal {showBanner(c,settings:w.settings)}}; if w.terminal {saveSnapshot();commit(w);clearNotifications(); if active, cues.contains(.finish) {showBanner(.finish,settings:w.settings)};syncAwake()} }
    func start() { guard !running else{return}; if let old=workout, old.terminal, !logs.contains(where:{$0.id==old.id}) {commit(old);guard logs.contains(where:{$0.id==old.id}) else{return}}; now=Date().timeIntervalSince1970; var w=PLNTWorkout(settings:settings,now:now); let cues=w.initialCue(); recovered=false; apply(w,cues:cues);saveSnapshot();syncAwake() }
    func tick() { now=Date().timeIntervalSince1970; guard var w=workout,!w.terminal,!w.paused else{return}; let old=w.phase,round=w.round; let cues=w.tick(now,audible:active); apply(w,cues:cues); if !w.terminal && (old != w.phase || round != w.round || now-lastSave>=1) {saveSnapshot();lastSave=now} }
    func pauseResume() { guard var w=workout,!w.terminal else{return}; now=Date().timeIntervalSince1970; audio.cancel(); if w.paused { w.resume(now);recovered=false;syncAwake() } else { w.pause(now);syncAwake() };apply(w,cues:[]);if !w.terminal{saveSnapshot()};clearNotifications() }
    func skip() { guard var w=workout,!w.paused else{return}; now=Date().timeIntervalSince1970; let cues=w.skipRest(now);apply(w,cues:cues);if !w.terminal{saveSnapshot()} }
    func extend() { guard var w=workout,!w.paused,w.phase == .rest else{return}; now=Date().timeIntervalSince1970;audio.cancel();let cues=w.extendRest(now);apply(w,cues:cues);if !w.terminal{saveSnapshot()} }
    func stop() { guard var w=workout,!w.terminal else{return};now=Date().timeIntervalSince1970;audio.cancel();w.stop(now);apply(w,cues:[]);recovered=false }
    func reset() {guard !running else{return};if let w=workout,!logs.contains(where:{$0.id==w.id}) {commit(w);guard logs.contains(where:{$0.id==w.id}) else{return}};workout=nil}
    func requestNotifications() { Task { do {let ok=try await center.requestAuthorization(options:[.alert,.sound]); if !ok{warning="Notifications disabled in iOS Settings."}} catch {warning="Notification permission unavailable."} } }
    private func clearNotifications() { notificationTask?.cancel(); notificationTask=nil;if let w=workout { let ids=(0..<60).map { "nettimer-\(w.id)-\($0)" }; center.removePendingNotificationRequests(withIdentifiers:ids); center.removeDeliveredNotifications(withIdentifiers:ids) } }
    func scene(_ phase:ScenePhase) {
        if phase == .active {active=true; clearNotifications(); if var w=workout,!w.paused,!w.terminal {now=Date().timeIntervalSince1970;_=w.tick(now,audible:false);apply(w,cues:[]);if !w.terminal{saveSnapshot()}};syncAwake()}
        else if phase == .background {active=false;syncAwake();audio.cancel();saveSnapshot();scheduleBackground()}
    }
    private func scheduleBackground() {
        clearNotifications();guard let w=workout,w.settings.notifications,!w.paused,!w.terminal else{return};let events=w.futureCues(Date().timeIntervalSince1970);let config=w.settings
        notificationTask=Task {let status=await center.notificationSettings(); guard !Task.isCancelled, status.authorizationStatus == .authorized || status.authorizationStatus == .provisional else{return}
            for (i,e) in events.enumerated() {guard !Task.isCancelled else{return};let delay=e.at-Date().timeIntervalSince1970;guard delay>0.1 else{continue};let c=UNMutableNotificationContent();c.title="NetTimer";c.body=config.notificationText(e.cue); if config.sound != .off {c.sound=UNNotificationSound(named:UNNotificationSoundName(rawValue:"plnt_"+e.cue.rawValue+".wav"))};let req=UNNotificationRequest(identifier:"nettimer-\(w.id)-\(i)",content:c,trigger:UNTimeIntervalNotificationTrigger(timeInterval:delay,repeats:false));try? await center.add(req);if Task.isCancelled{center.removePendingNotificationRequests(withIdentifiers:[req.identifier]);return} }
        }
    }
}
func PLNTclock(_ value:Double)->String {let s=max(0,Int(value.rounded(.down)));return String(format:"%02d:%02d",s/60,s%60)}
@MainActor struct PLNetTimerView: View {
    @StateObject private var model = PLNTModel()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.plSessionVisible) private var visible
    @Environment(\.colorScheme) private var hostScheme
    private let timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()
    var body: some View {
        PLNTRootView(m: model)
            .environment(\.colorScheme, model.settings.theme == .dark ? .dark : model.settings.theme == .light ? .light : hostScheme)
            .onReceive(timer) { _ in if scenePhase == .active { model.tick() } }
            .onChange(of: scenePhase) { model.scene($0) }
            .onChange(of: visible) { if !$0 { model.releaseScreenAwake() } else { model.refreshScreenAwake() } }
            .onAppear { model.scene(scenePhase); if visible { model.refreshScreenAwake() } }
    }
}
@MainActor struct PLNTRootView:View {
    @Environment(\.plSessionVisible) private var visible
    @ObservedObject var m:PLNTModel; @State private var stopConfirm=false; @State private var showSettings=false; @State private var showHistory=false
    private var phase:PLNTPhase {m.workout?.phase ?? .ready}
    private var tint:Color {phase == .work ? Color(red:36/255.0,green:150/255.0,blue:72/255.0) : phase == .rest ? Color(red:21/255.0,green:150/255.0,blue:185/255.0) : .orange}
    private var label:String {m.workout == nil ? "READY" : phase.rawValue.uppercased()}
    private var remain:Double {m.workout.map{$0.remaining(m.now)} ?? Double(m.settings.work)}

    var body:some View {NavigationStack {ScrollView {VStack(spacing:15) {
        if let w=m.workout,w.terminal {summary(w)} else {
            Text("ROUND \(min((m.workout?.round ?? 0)+1,m.workout?.plan.count ?? m.settings.rounds)) / \(m.workout?.plan.count ?? m.settings.rounds)").font(.headline).foregroundStyle(.secondary)
            TimelineView(.animation(minimumInterval:1.0/60.0,paused: !visible || !m.running || m.workout?.paused == true)) { context in
                let time=context.date.timeIntervalSince1970
                let seconds=m.workout.map{$0.remaining(time)} ?? Double(m.settings.work)
                let fraction=m.workout.map{$0.progress(time)} ?? 1
                ZStack {
                    Circle().stroke(tint.opacity(0.18),lineWidth:14)
                    Circle().trim(from:0,to:fraction).stroke(tint,style:StrokeStyle(lineWidth:14,lineCap:.round)).rotationEffect(.degrees(-90))
                    VStack(spacing:10){Text(m.workout?.paused == true ? "PAUSED" : label).font(.headline).foregroundStyle(tint);Text(PLNTclock(ceil(seconds))).font(.system(size:79,weight:.bold,design:.rounded)).monospacedDigit().minimumScaleFactor(0.45).lineLimit(1).padding(.horizontal,18)}
                }
            }.frame(maxWidth:310).aspectRatio(1,contentMode:.fit).padding(10)
            if m.recovered {Text("Recovered session paused at last saved checkpoint. Resume or stop.").font(.footnote).foregroundStyle(.orange)}
            ProgressView(value:Double(m.workout?.completed ?? 0),total:Double(m.workout?.plan.count ?? m.settings.rounds)).tint(tint)
            if m.running {
                if phase == .rest {Button {m.extend()} label:{Label("+10s",systemImage:"plus.circle").modifier(PLNTLargeControl())}.buttonStyle(PLNTTimerControlStyle(fill:tint,ink:.white)).disabled(m.workout?.paused == true)}
                Button {m.pauseResume()} label:{Label(m.workout?.paused == true ? "Resume":"Pause",systemImage:m.workout?.paused == true ? "play.fill":"pause.fill").modifier(PLNTLargeControl())}.buttonStyle(PLNTTimerControlStyle(fill:tint,ink:.white))
                HStack(spacing:15) {Button(role:.destructive){stopConfirm=true} label:{Label("Stop",systemImage:"stop.fill").modifier(PLNTLargeControl())}.buttonStyle(PLNTTimerControlStyle(fill:Color(uiColor:.secondarySystemFill),ink:.red));if phase == .rest {Button {m.skip()} label:{Label("Skip",systemImage:"forward.fill").modifier(PLNTLargeControl())}.buttonStyle(PLNTTimerControlStyle(fill:Color(uiColor:.secondarySystemFill),ink:tint)).disabled(m.workout?.paused == true || remain<=3)}}
            } else {Button {m.start();if m.settings.notifications{m.requestNotifications()}} label:{Label("Start",systemImage:"play.fill").modifier(PLNTLargeControl())}.buttonStyle(PLNTTimerControlStyle(fill:Color(red:36/255.0,green:150/255.0,blue:72/255.0),ink:.white))}
        }
        if !m.warning.isEmpty {Text(m.warning).font(.footnote).foregroundStyle(.orange)}
    }.padding(24)}.navigationTitle("NetTimer").toolbar {ToolbarItem(placement:.navigationBarLeading){Button {showHistory=true} label:{Image(systemName:"clock.arrow.circlepath")}.accessibilityLabel("History")};ToolbarItem(placement:.navigationBarTrailing){Button {showSettings=true} label:{Image(systemName:"gearshape")}.accessibilityLabel("Settings").disabled(m.running)}}.onChange(of:visible) { if !$0 { showSettings=false; showHistory=false; stopConfirm=false } }.overlay(alignment:.top) { if let banner=m.banner { Text(banner).font(.subheadline.bold()).padding(12).background(.regularMaterial,in:RoundedRectangle(cornerRadius:12)).padding().allowsHitTesting(false) } }.sheet(isPresented:$showSettings){PLNTSettingsView(m:m)}.sheet(isPresented:$showHistory){PLNTHistoryView(m:m)}.confirmationDialog("Stop this workout?",isPresented:$stopConfirm,titleVisibility:.visible){Button("Stop and save",role:.destructive){m.stop()};Button("Cancel",role:.cancel){}}}}
    @ViewBuilder func summary(_ w:PLNTWorkout)->some View { Image(systemName:w.phase == .finished ? "checkmark.circle.fill":"stop.circle").font(.system(size:72)).foregroundStyle(w.phase == .finished ? Color.green : .orange);Text(w.phase == .finished ? "Workout complete":"Workout stopped").font(.title.bold());Text("\(w.completed) / \(w.plan.count) rounds");HStack {metric("Work",w.workElapsed);metric("Rest",w.restElapsed)};HStack{metric("Active total",w.workElapsed+w.restElapsed);metric("Paused",w.pausedElapsed)};Text(m.logs.contains(where:{$0.id==w.id}) ? "Saved to history":"Save pending").font(.footnote);Button("Done"){m.reset()}.buttonStyle(.borderedProminent);Button("Repeat"){m.start()}.buttonStyle(.bordered) }
    func metric(_ title:String,_ seconds:Double)->some View {VStack{Text(title).font(.caption).foregroundStyle(.secondary);Text(PLNTclock(seconds)).font(.title.monospacedDigit().bold())}.frame(maxWidth:.infinity).padding().background(.secondary.opacity(0.1),in:RoundedRectangle(cornerRadius:12))}
}
struct PLNTLargeControl: ViewModifier { func body(content:Content)->some View {content.font(.system(size:23,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth:.infinity,minHeight:67)} }
struct PLNTTimerControlStyle: ButtonStyle {
    var fill:Color; var ink:Color
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration:Configuration)->some View {configuration.label.foregroundStyle(ink).background(fill,in:RoundedRectangle(cornerRadius:15)).contentShape(RoundedRectangle(cornerRadius:15)).opacity(enabled ? (configuration.isPressed ? 0.75 : 1) : 0.4)}
}
@MainActor struct PLNTSettingsView:View {
    @ObservedObject var m:PLNTModel; @Environment(\.dismiss) private var dismiss
    var body:some View {NavigationStack{Form {
        Section("Workout") {Stepper("Rounds: \(m.settings.rounds)",value:$m.settings.rounds,in:1...100); duration("Work",value:$m.settings.work);duration("Rest",value:$m.settings.rest)}
        Section("Audio") {Picker("Sound",selection:$m.settings.sound){ForEach(PLNTSoundMode.allCases,id:\.self){Text($0.rawValue.capitalized).tag($0)}};Toggle("Lower music during cue",isOn:$m.settings.duck);Text("When lowering is off, music and cues mix at normal music volume.").font(.caption);if m.settings.sound == .voice {Picker("Voice",selection:$m.settings.language){Text("English").tag("en-US");Text("Tiếng Việt").tag("vi-VN")}};Slider(value:$m.settings.volume,in:0...1){Text("Cue volume")};Menu("Preview cue"){ForEach([PLNTCue.workStart,.restStart,.half,.three,.two,.one,.finish],id:\.self){cue in Button(cue.rawValue){m.audio.play(cue,settings:m.settings)}}};Toggle("Vibration",isOn:$m.settings.vibrate)}
        Section("Appearance") {Picker("Theme",selection:Binding(get:{m.settings.theme},set:{m.settings.appearance=$0})){ForEach(PLNTTheme.allCases,id:\.self){Text($0.rawValue.capitalized).tag($0)}}}
        Section("Notifications") {Toggle("Notifications",isOn:$m.settings.notifications);if m.settings.notifications {Toggle("Custom messages",isOn:Binding(get:{m.settings.customAlerts ?? false},set:{m.settings.customAlerts=$0}));if m.settings.customAlerts == true {TextField("Work message",text:Binding(get:{m.settings.workMessage ?? ""},set:{m.settings.workMessage=String($0.prefix(200))}));TextField("Rest message",text:Binding(get:{m.settings.restMessage ?? ""},set:{m.settings.restMessage=String($0.prefix(200))}));TextField("Finish message",text:Binding(get:{m.settings.finishMessage ?? ""},set:{m.settings.finishMessage=String($0.prefix(200))}));Button("Test rest notification"){m.previewAlert(.restStart)}};Button("Request notification permission"){m.requestNotifications()}};Text("Lock-screen alerts are best effort; may use beeps even in Voice mode. Keep app visible for precise cues.").font(.caption)}
        Section("Advanced") {Toggle("Initial 3s preparation",isOn:$m.settings.initialReady);Toggle("Rest after last round",isOn:$m.settings.finalRest);Toggle("Customize each round",isOn:$m.settings.advanced);if m.settings.advanced {ForEach(0..<m.settings.rounds,id:\.self){i in DisclosureGroup("Round \(i+1)"){duration("Work",value:binding(i,true));duration("Rest",value:binding(i,false))}};Button("Reset overrides",role:.destructive){m.settings.custom=[:]}}}
    }.overlay(alignment:.top) { if let banner=m.banner { Text(banner).font(.subheadline.bold()).padding(12).background(.regularMaterial,in:RoundedRectangle(cornerRadius:12)).padding().allowsHitTesting(false) } }.navigationTitle("Settings").toolbar {ToolbarItem(placement:.confirmationAction){Button("Done"){m.audio.cancel();m.settings=m.settings.normalized();dismiss()}}}}}
    func duration(_ title:String,value:Binding<Int>)->some View {
        HStack {Text(title);Spacer();Picker("Minutes",selection:Binding(get:{min(120,max(0,value.wrappedValue/60))},set:{value.wrappedValue=min(7200,max(3,$0*60+value.wrappedValue%60))})){ForEach(0...120,id:\.self){Text("\($0)m").tag($0)}}.pickerStyle(.menu);Picker("Seconds",selection:Binding(get:{value.wrappedValue%60},set:{value.wrappedValue=min(7200,max(3,value.wrappedValue/60*60+$0))})){ForEach(0...59,id:\.self){Text("\($0)s").tag($0)}}.pickerStyle(.menu)}
    }
    func binding(_ i:Int,_ work:Bool)->Binding<Int>{Binding(get:{let p=m.settings.custom[i] ?? PLNTRoundPlan(work:m.settings.work,rest:m.settings.rest);return work ? p.work:p.rest},set:{v in var p=m.settings.custom[i] ?? PLNTRoundPlan(work:m.settings.work,rest:m.settings.rest);if work{p.work=v}else{p.rest=v};m.settings.custom[i]=p})}
}
@MainActor struct PLNTHistoryView:View {
    @ObservedObject var m:PLNTModel; @Environment(\.dismiss) private var dismiss
    @State private var period="Week"; @State private var editing:PLNTWorkoutLog?; @State private var removing:PLNTWorkoutLog?
    private var filtered:[PLNTWorkoutLog]{let cal=Calendar.current;let now=Date();return m.logs.filter{l in switch period {case "Today":return cal.isDate(l.started,inSameDayAs:now);case "Week":return cal.isDate(l.started,equalTo:now,toGranularity:.weekOfYear);case "Month":return cal.isDate(l.started,equalTo:now,toGranularity:.month);default:return true}}.sorted{$0.started>$1.started}}
    var body:some View { NavigationStack { List {
        Section {Picker("Period",selection:$period){ForEach(["Today","Week","Month","All"],id:\.self){Text($0)}}.pickerStyle(.segmented);Text("Work: \(PLNTclock(filtered.reduce(0){$0+$1.work}))").font(.title.bold());Text("\(filtered.count) sessions")}
        Section("Sessions") {ForEach(filtered){l in
            VStack(alignment:.leading,spacing:5){HStack{Text(l.started,format:.dateTime.day().month().year().hour().minute());Spacer();Text(PLNTclock(l.work)).bold().monospacedDigit()};Text("\(l.completed)/\(l.planned) rounds • Rest \(PLNTclock(l.rest)) • \(l.outcome.rawValue)").font(.caption).foregroundStyle(.secondary)}
                .contentShape(Rectangle()).onTapGesture{if !m.running {editing=l}}
                .swipeActions(edge:.trailing,allowsFullSwipe:false){Button(role:.destructive){removing=l}label:{Label("Delete",systemImage:"trash")}.disabled(m.running);Button{editing=l}label:{Label("Edit",systemImage:"pencil")}.tint(.blue).disabled(m.running)}
        };if filtered.isEmpty{Text("No workouts yet").foregroundStyle(.secondary)};if m.running{Text("Finish or stop the active session before editing history.").font(.caption)} }
        if !m.warning.isEmpty{Text(m.warning).font(.footnote).foregroundStyle(.orange)}
    }.navigationTitle("History").toolbar{ToolbarItem(placement:.confirmationAction){Button("Done"){dismiss()}}}.sheet(item:$editing){log in PLNTHistoryEditor(log:log){m.updateLog($0)}}.alert("Delete this session?",isPresented:Binding(get:{removing != nil},set:{if !$0{removing=nil}})){Button("Delete",role:.destructive){if let l=removing{m.deleteLog(l.id)};removing=nil};Button("Cancel",role:.cancel){removing=nil}}message:{Text("This removes the session from your totals.")}} }
}
@MainActor struct PLNTHistoryEditor:View {
    let log:PLNTWorkoutLog; let save:(PLNTWorkoutLog)->Bool
    @Environment(\.dismiss) private var dismiss
    @State private var saveFailed=false; @State private var start:Date; @State private var work:Int; @State private var rest:Int; @State private var completed:Int; @State private var planned:Int; @State private var finished:Bool
    init(log:PLNTWorkoutLog,save:@escaping(PLNTWorkoutLog)->Bool){self.log=log;self.save=save;_start=State(initialValue:log.started);_work=State(initialValue:Int(log.work.rounded()));_rest=State(initialValue:Int(log.rest.rounded()));_completed=State(initialValue:log.completed);_planned=State(initialValue:log.planned);_finished=State(initialValue:log.outcome == .finished)}
    private var corrected:PLNTWorkoutLog?{log.corrected(start:start,workSeconds:work,restSeconds:rest,completed:completed,planned:planned,finished:finished)}
    var body:some View {NavigationStack{Form{Section("Session"){DatePicker("Date & time",selection:$start);Stepper("Planned rounds: \(planned)",value:$planned,in:1...100).onChange(of:planned){completed=min(completed,$0)};Stepper("Completed rounds: \(completed)",value:$completed,in:0...max(0,planned));Toggle("Completed session",isOn:$finished)};Section("Actual elapsed totals"){HStack{Text("Work (seconds)");TextField("Work",value:$work,format:.number).keyboardType(.numberPad).multilineTextAlignment(.trailing)};HStack{Text("Rest (seconds)");TextField("Rest",value:$rest,format:.number).keyboardType(.numberPad).multilineTextAlignment(.trailing)};Text("Active total: \(PLNTclock(Double(max(0,work))+Double(max(0,rest))))");Text("Pause and preparation are preserved separately.").font(.caption)};if corrected == nil{Text("Check durations and round counts. Completed sessions require all rounds.").foregroundStyle(.red)};if saveFailed{Text("Could not save. Existing history is unchanged.").foregroundStyle(.red)}}.navigationTitle("Edit session").toolbar{ToolbarItem(placement:.cancellationAction){Button("Cancel"){dismiss()}};ToolbarItem(placement:.confirmationAction){Button("Save"){if let corrected, save(corrected){dismiss()}else{saveFailed=true}}.disabled(corrected == nil)}}}}
}
