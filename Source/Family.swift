import Cocoa
import SceneKit

// Query the window server once per interval, even on a multi-display desktop.
final class DockFrames {
    private var nextScan=0.0
    private var scanning=false
    private var bounds=[CGRect]()
    private var frames=[ObjectIdentifier:CGRect]()
    func frame(on screen:NSScreen,now:Double)->CGRect {
        let key=ObjectIdentifier(screen)
        if !scanning,now>=nextScan,let top=NSScreen.screens.first?.frame.maxY {
            nextScan=now+0.19
            scanning=true
            DispatchQueue.global(qos:.utility).async { [weak self] in
                let result=DockFrames.scan(top)
                DispatchQueue.main.async { [weak self] in
                    guard let self=self else {return}
                    self.scanning=false
                    self.frames.removeAll(keepingCapacity:true)
                    self.bounds=result
                }
            }
        }
        if let frame=frames[key] {return frame}
        let full=screen.frame
        let reserved=screen.visibleFrame.minY-full.minY
        var best=CGRect.null
        for rect in bounds {
            let clip=rect.intersection(full)
            guard !clip.isNull, clip.width>135, clip.height>15,clip.height<210,clip.width>clip.height*2,
                  abs(clip.minY-full.minY)<12 else {continue}
            if best.isNull || clip.height>best.height {best=clip}
        }
        if best.isNull && reserved>12 {
            best=CGRect(x:full.minX,y:full.minY,width:full.width,height:reserved)
        }
        frames[key]=best
        return best
    }
    private static func scan(_ top:CGFloat)->[CGRect] {
        var bounds=[CGRect]()
        let windows=CGWindowListCopyWindowInfo(.optionOnScreenOnly,kCGNullWindowID) as? [[String:Any]] ?? []
        for item in windows where item[kCGWindowOwnerName as String] as? String=="Dock" {
            guard let raw=item[kCGWindowBounds as String] as? [String:Any],
                  var rect=CGRect(dictionaryRepresentation:raw as CFDictionary) else {continue}
            rect.origin.y=top-rect.maxY
            bounds.append(rect)
        }
        return bounds
    }
}

final class Family {
    let docks=DockFrames()
    let loadGuard=LoadGuard()
    private(set) var animationTimer:Timer?
    private var launched=false
    private var displaysAsleep=false
    private var observers=[NSObjectProtocol]()

    private func watchDisplays(){
        let center=NSWorkspace.shared.notificationCenter
        for event in [NSWorkspace.screensDidSleepNotification,NSWorkspace.screensDidWakeNotification] {
            observers.append(center.addObserver(forName:event,object:nil,queue:.main){[weak self] note in
                self?.setDisplaysAsleep(note.name==NSWorkspace.screensDidSleepNotification)
            })
        }
    }
    func setDisplaysAsleep(_ asleep:Bool){
        displaysAsleep=asleep
        if !asleep {
            let now=ProcessInfo.processInfo.systemUptime
            for p in pets {p.last=now}
        }
        updateTimer()
    }
    deinit {
        animationTimer?.invalidate()
        for observer in observers {NSWorkspace.shared.notificationCenter.removeObserver(observer)}
    }
    func updateTimer(){
        guard launched else {return}
        if displaysAsleep || loadGuard.exiting || allHidden {
            animationTimer?.invalidate()
            animationTimer=nil
            if !loadGuard.exiting {meadow.panel.orderOut(nil)}
        } else if animationTimer==nil {
            last=ProcessInfo.processInfo.systemUptime
            let timer=Timer(timeInterval:1/60.0,repeats:true){[weak self] _ in self?.tick()}
            animationTimer=timer
            RunLoop.main.add(timer,forMode:.common)
        }
    }
    let status=NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
    lazy var dashboard=PetDashboard()
    lazy var flock=Flock()
    lazy var meadow=Meadow()
    var allHidden:Bool {visible==0 && !flock.enabled && !meadow.pond.enabled}
    var pets=[PetView](), team=[PetView]()
    var mode=3
    private(set) var visible=7
    func enabled(_ i:Int)->Bool {visible & (1 << i) != 0}
    func canPlay(_ kind:Activity)->Bool { kind == .tag ? visible & 6 == 6 : visible==7 }
    func setVisible(_ mask:Int){
        guard mask != visible,let area=NSScreen.main?.visibleFrame else {return}
        if team.contains(where:{mask & (1 << $0.species)==0}) {finish()}
        let prior=visible
        visible=mask
        mode=3
        for (i,p) in pets.enumerated(){
            if !enabled(i) {
                p.clearToy();p.resetAction()
                p.meal=0;p.love=0;p.velocity=0;p.gait=0
                p.pressed=false;p.dragging=false
                p.panel.orderOut(nil)
            } else if prior & (1 << i)==0 {
                p.last=ProcessInfo.processInfo.systemUptime
                p.applyWidth(width(i))
                p.nextStop=p.last+Double.random(in:5...11)
                p.nextVisit=p.last+Double.random(in:25...60)
                p.nextMatch=p.last+Double.random(in:120...240)
                p.hop=2;p.onDock=false
                let center=area.midX+[0.0,-1,1][i]*min(area.width*0.25,245)
                p.panel.setFrameOrigin(NSPoint(x:center-p.bounds.width/2,y:area.minY))
                p.panel.orderFrontRegardless()
            } else if p.bounds.width != width(i) {p.applyWidth(width(i))}
        }
        next=ProcessInfo.processInfo.systemUptime+15
        UserDefaults.standard.set(3,forKey:"roster")
        UserDefaults.standard.set(mask,forKey:"visiblePets")
        updateTimer()
        dashboard.refresh()
    }
    var next=0.0, last=0.0, age:CGFloat=0
    enum Activity { case soccer, tag, nap }
    var activity=Activity.soccer
    var upcoming=Activity.tag
    var napLength:CGFloat=0
    private(set) var hugging=false
    var runs=0
    var stage=0
    var passX:CGFloat=0,passBase:CGFloat=0
    var ball:NSPanel?
    var side:CGFloat=1
    var route=[2,1,0]
    private var kickoff=[CGFloat]()
    func launch(){
        for i in 0..<3 {
            let p=PetView(frame:NSRect(x:0,y:0,width:100,height:100))
            p.launch(i)
            pets.append(p)
        }
        let saved=UserDefaults.standard.object(forKey:"roster") as? Int ?? 3
        let mask=UserDefaults.standard.object(forKey:"visiblePets") as? Int
        show((0...3).contains(saved) ? saved:3,mask:mask)
        flock.launch()
        launched=true
        #if !PIP_TESTS
        watchDisplays()
        loadGuard.start()
        #endif
        updateTimer()
    }
    // Preserve the size ordering in group mode and remember independent solo preferences.
    var base:CGFloat = CGFloat(UserDefaults.standard.double(forKey:"groupSize"))
    func width(_ i:Int)->CGFloat {
        if mode==3 {
            return (((120...220).contains(base) ? base:144)*[1,0.375,0.62][i]).rounded()
        }
        let solo=CGFloat(UserDefaults.standard.double(forKey:i==0 ? "size":"size-\(i)"))
        return (52...220).contains(solo) ? solo:100
    }
    func resizeGroup(_ change:CGFloat){
        let newBase=max(120,min(220,width(0)+change))
        guard newBase != width(0) else {return}
        if !team.isEmpty {finish()}
        base=newBase
        UserDefaults.standard.set(Double(base),forKey:"groupSize")
        for p in pets {p.applyWidth(width(p.species))}
    }
    func show(_ index:Int,mask:Int?=nil){
        finish()
        mode=index
        visible=index==3 ? ((mask ?? 7) & 7) : 1<<index
        guard let screen=NSScreen.main?.visibleFrame else {return}
        last=ProcessInfo.processInfo.systemUptime
        for (i,p) in pets.enumerated(){
            p.meal=0;p.love=0;p.pressed=false;p.dragging=false
            p.clearToy()
            p.applyWidth(width(i))
            p.resetAction()
            p.last=last
            if !enabled(i) {p.panel.orderOut(nil);continue}
            let center=screen.midX+(index==3 ? [0,-1.0,1.0][i]*min(screen.width*0.25,245) : 0)
            p.panel.setFrameOrigin(NSPoint(x:center-p.bounds.width/2,y:screen.minY))
            p.direction=i==1 ? -1:1
            p.rest=last+Double(i)*0.45
            p.nextStop=last+Double.random(in:6...11)
            p.panel.orderFrontRegardless()
        }
        status.button?.target=dashboard
        status.button?.action=#selector(PetDashboard.toggle(_:))
        status.button?.sendAction(on:[.leftMouseUp,.rightMouseUp])
        status.button?.title=""
        let icon=NSImage(systemSymbolName:"pawprint.fill",accessibilityDescription:"Pip")
        icon?.isTemplate=true
        status.button?.image=icon
        status.button?.toolTip=index==3 ? "Pip and friends":"Pip"
        UserDefaults.standard.set(index,forKey:"roster")
        UserDefaults.standard.set(visible,forKey:"visiblePets")
        next=last+Double.random(in:10...18)
        updateTimer()
        dashboard.refresh()
    }
    // Keep the kitten's panel for hit testing, but render her with Pip for depth occlusion.
    var nest:Node?
    func shareScene(_ enabled:Bool){
        guard enabled != (nest != nil),pets.count==3,let kitten=pets[1].companion else {return}
        let pip=pets[0], cat=pets[1]
        SCNTransaction.begin()
        SCNTransaction.animationDuration=0
        if enabled {
            let scale=cat.bounds.width/pip.bounds.width
            let anchor=joint(pip.pet.scene.rootNode,0,0,0)
            anchor.scale=V(scale,scale,scale)
            let x=(cat.panel.frame.midX-pip.panel.frame.minX)*pip.bounds.width/pip.panel.frame.width
            let y=cat.panel.frame.minY-pip.panel.frame.minY+scale*pip.projectPoint(V()).y
            let depth=pip.projectPoint(V(0,0,1.64)).z
            anchor.position=pip.unprojectPoint(V(x,y,depth))
            anchor.addChildNode(kitten.root)
            nest=anchor
        } else {
            cat.pet.scene.rootNode.addChildNode(kitten.root)
            nest?.removeFromParentNode()
            nest=nil
        }
        SCNTransaction.commit()
    }
    func finish(){
        hugging=false
        shareScene(false)
        if let ball=ball {for p in team where p.toy===ball {p.clearToy()}}
        ball?.orderOut(nil)
        ball=nil
        for (i,p) in team.enumerated(){
            p.snuggle=0;p.wakeBeat=nil;p.dozing=false;p.nuzzle=0;p.idle=0;p.socialSpeed=nil
            p.groupX=nil;p.strikeTime=1;p.bounce=0;p.watch=0
            p.rest=p.last+0.65+Double(i)*0.4
            p.nextStop=p.last+Double.random(in:6...12)
            p.direction=activity == .nap ? (p.species==1 ? -1:1) : (i==0 ? -1:1)
            if activity == .nap && p.species==0 {p.rest+=2.5}
        }
        team=[]
        next=ProcessInfo.processInfo.systemUptime+Double.random(in:30...55)
    }
    func start(manual:Bool){
        guard canPlay(.soccer) else {return}
        finish()
        guard let screen=pets[0].panel.screen ?? NSScreen.main else {return}
        if manual {
            for p in pets {
                p.resetAction();p.clearToy();p.meal=0;p.love=0
                if p.panel.screen != screen {
                    p.panel.setFrameOrigin(NSPoint(x:screen.visibleFrame.midX-p.bounds.width/2,y:screen.visibleFrame.minY))
                }
            }
        }
        activity = .soccer
        for p in pets {p.playX=nil;p.focus=nil}
        team=pets.sorted{$0.panel.frame.midX<$1.panel.frame.midX}
        side=meadow.pond.enabled || Bool.random() ? 1:-1
        route=side>0 ? [2,1,0]:[0,1,2]
        age=0;stage=0
        let area=screen.visibleFrame
        let width=team.map{$0.bounds.width}.max()!
        let gap=min(1.78*width,area.width*0.30)
        kickoff=(0..<3).map {area.midX+CGFloat($0-1)*gap}
        for (i,p) in team.enumerated(){
            p.groupX=p.panel.frame.midX
            p.watch=i==2 ? -1.08:1.08
        }
    }
    func tick(){
        let now=ProcessInfo.processInfo.systemUptime
        let dt=max(0,min(0.07,now-last))
        last=now
        guard !displaysAsleep,!loadGuard.exiting else {return}
        let main=NSScreen.main
        let area=main?.visibleFrame
        let first=pets.first{enabled($0.species)}
        let dockPet=flock.enabled ? pets.first{enabled($0.species) && $0.panel.screen==main}:nil
        flock.tick(dt,area:area,groundPet:dockPet)
        if let first=first {
            let ground=first.panel.screen==main ? area:first.panel.screen?.visibleFrame
            meadow.tick(dt,first,area:ground)
        } else if meadow.pond.enabled,let screen=main {
            let anchor=pets[0]
            anchor.dock=docks.frame(on:screen,now:now)
            meadow.tick(dt,anchor,area:area)
        } else if meadow.panel.isVisible {meadow.panel.orderOut(nil)}
        if visible==0 {return}
        for owner in pets where owner.justKicked {relay(owner)}
        noticePlay(dt)
        let mouse=NSEvent.mouseLocation
        func step(_ pet:PetView){
            guard let screen=pet.panel.screen ?? main else {return}
            let visible=screen==main ? (area ?? screen.visibleFrame):screen.visibleFrame
            pet.step(now:now,mouse:mouse,screen:screen,area:visible)
        }
        if mode != 3 {step(pets[mode]);return}
        if !team.isEmpty {
            switch activity {
            case .soccer: game(dt)
            case .tag: chase(dt)
            case .nap: cuddle(dt)
            }
        } else {
            if now>next && canPlay(.tag) {
                if visible != 7 {upcoming = .tag}
                if upcoming == .soccer && !pets.allSatisfy({$0.autoSoccer}) { upcoming = .tag }
                let participants=upcoming == .tag ? Array(pets.suffix(2)):pets
                if participants.allSatisfy({$0.duckGoal==nil && $0.playX==nil && $0.available && $0.panel.screen==participants[0].panel.screen && $0.hop>=1.23 && (upcoming == .nap || $0.asleep==0)}) {
                    switch upcoming {
                    case .tag: social(.tag,manual:false);upcoming = .nap
                    case .nap: social(.nap,manual:false);upcoming = .soccer
                    case .soccer: start(manual:false);upcoming = .tag
                    }
                } else if now-next>20 {
                    upcoming = upcoming == .tag ? .nap:.tag
                    next=now+6
                }
            }
            if team.isEmpty {avoidCrowding()}
        }
        for p in pets where enabled(p.species) {step(p)}
    }
    func social(_ kind:Activity,manual:Bool){
        guard canPlay(kind) else {return}
        finish()
        activity=kind
        team=kind == .tag ? Array(pets.suffix(2)):pets
        guard let screen=team[0].panel.screen ?? NSScreen.main else {finish();return}
        let area=screen.visibleFrame
        for p in team {
            if manual {
                p.resetAction();p.clearToy();p.meal=0;p.love=0
                if p.panel.screen != screen {
                    p.panel.setFrameOrigin(NSPoint(x:area.midX-p.bounds.width/2,y:area.minY))
                }
            }
            p.idle=0
            p.playX=nil;p.focus=nil
            p.groupX=p.panel.frame.midX
        }
        age=0;stage=0
        if kind == .tag {
            team.sort{$0.panel.frame.midX<$1.panel.frame.midX}
            let center=(team[0].panel.frame.midX+team[1].panel.frame.midX)/2
            let gap=team.map{$0.bounds.width}.max()!*0.51
            let x=max(area.minX+gap*2,min(area.maxX-gap*2,center))
            side=x>area.midX ? -1:1
            runs=Int.random(in:2...3)
            for (i,p) in team.enumerated(){
                p.groupX=x+(i==0 ? -gap:gap)
                p.watch=i==0 ? 1.07:-1.07
            }
        } else {
            // Choose a patch of ground where all three can rest at the same height.
            let w=pets[0].bounds.width
            let median=team.map{$0.panel.frame.midX}.sorted()[1]
            // The Cuddle button is explicit. Choose an arrangement once per automatic nap.
            hugging=manual || Int.random(in:0..<3)==0
            let offsets:[CGFloat]=hugging ? [0,-0.244*w,0.286*w]:[0,-0.67*w,0.69*w]
            let margin=w*(hugging ? 0.75:1.02)
            let centers=stride(from:area.minX+margin,through:area.maxX-margin,by:12).filter{ x in
                let heights=team.enumerated().map{ $0.element.ground(at:x+offsets[$0.offset],area) }
                return heights.max()!-heights.min()!<2
            }
            let center=centers.min{abs($0-median)<abs($1-median)} ?? area.midX
            napLength=CGFloat.random(in:22...36)
            for (i,p) in team.enumerated(){
                p.groupX=center+offsets[i]
                p.watch=[0,0.74,-0.69][i]
                p.socialSpeed=1.16
            }
            pets[2].panel.orderFrontRegardless()
            pets[1].panel.orderFrontRegardless()
        }
    }
    var gathered:Bool {
        team.allSatisfy { p in
            guard let x=p.groupX,let area=p.panel.screen?.visibleFrame else {return false}
            let half=p.bounds.width/2
            let target=max(area.minX+half,min(area.maxX-half,x))
            return abs(p.panel.frame.midX-target)<4 && abs(p.velocity)<0.08 && p.hop>=1.23
        }
    }
    func chase(_ dt:CGFloat){
        age+=dt
        if age>32 {finish();return}
        let lead=team[side>0 ? 1:0], follower=team[side>0 ? 0:1]
        let w=team.map{$0.bounds.width}.max()!
        guard let area=(lead.panel.screen ?? NSScreen.main)?.visibleFrame else {finish();return}
        if stage==0 {
            if gathered {stage=1;age=0}
        } else if stage==1 {
            lead.bounce=exp(-pow((age-0.35)/0.135,2))
            follower.nuzzle=side*0.21*sin(.pi*min(1,age/0.74))
            if age>0.76 {
                let distance=min(area.width*0.42,w*CGFloat.random(in:3.0...5.4))
                lead.groupX=max(area.minX+w*0.7,min(area.maxX-w*0.7,lead.panel.frame.midX+side*distance))
                lead.watch = -side*1.04
                lead.bounce=0;follower.nuzzle=0
                stage=2;age=0
            }
        } else if stage==2 {
            let gap=(lead.panel.frame.midX-follower.panel.frame.midX)*side
            let pace=w*(1.13+0.14*sin(age*3.3))
            lead.socialSpeed=min(1.95,pace/lead.bounds.width)*max(0.28,1-ease((gap/w-1.74)/1.58))
            if age>0.34 {
                follower.groupX=lead.panel.frame.midX-side*w*0.82
                follower.socialSpeed=min(2.16,(pace+w*0.25)/follower.bounds.width)
                follower.watch=side*1.04
                if gathered {
                    lead.love=0.73;follower.love=0.83
                    runs-=1
                    if runs==0 {stage=3} else {side *= -1;stage=1}
                    age=0
                }
            }
        } else if age>1.12 {finish()}
    }
    func cuddle(_ dt:CGFloat){
        age+=dt
        if stage==0 {
            if age>65 {finish();return}
            if gathered {stage=1;age=0}
            return
        }
        for (i,p) in team.enumerated(){
            let delay:CGFloat=[0.76,1.53,0][i]
            let t=age-delay
            p.nuzzle=(i==1 ? -1:1)*0.17*exp(-pow((t-0.62)/0.42,2))
            // The puppy lifts off Pip first. The kitten waits for the trunk to unwrap.
            let wake=age-napLength-[6.8,3.4,0][i]
            p.wakeBeat=wake>=0 ? wake:nil
            p.dozing=t>1.18 && wake<0
            let tuck=ease((t-0.61)/1.87)*(1-ease(wake/1.35))
            p.watch=([0,0.74,-0.69][i]+[0.045,0.34,-0.17][i]*tuck)*(1-ease(wake/1.5))
        }
        if age>=napLength+3.45 {meadow.pond.beginWake()}
        shareScene(hugging && age>3.4 && age<napLength+3.3)
        // Wait for the kitten to curl up. Release her before anyone stands.
        pets[0].snuggle=hugging ? ease((age-4.3)/2.67)*(1-ease((age-napLength-1.39)/1.8)):0
        pets[2].snuggle=hugging ? ease((age-2.1)/2.21)*(1-ease((age-napLength+0.84)/1.13)):0
        if age>napLength+10.4 {finish()}
    }
    func avoidCrowding(){
        for a in pets where enabled(a.species) && a.duckGoal==nil && a.playX==nil && a.available {
            for b in pets where enabled(b.species) && a !== b {
                let gap=b.panel.frame.midX-a.panel.frame.midX
                let spacing=(a.bounds.width+b.bounds.width)*0.46
                guard abs(gap)<spacing, gap*a.direction>0, a.panel.screen==b.panel.screen else {continue}
                a.direction *= -1
                if a.last>a.rest {a.rest=a.last+0.36}
                break
            }
        }
    }
    private func relay(_ owner:PetView){
        guard let area=owner.panel.screen?.visibleFrame else {return}
        let direction=owner.kickSide
        let edge=direction>0 ? area.maxX:area.minX
        let space=(edge-owner.ballX)*direction-108
        guard space>135 else {return}
        let shared=activity == .soccer && stage==2 && owner.toy===ball
        let candidates=(shared ? team:pets).filter { p in
            guard p !== owner,enabled(p.species),p.available,p.duckGoal==nil,
                  p.panel.screen==owner.panel.screen,p.hop>=1.23,p.seated<0.12,
                  p.wakeTime==0,!p.dozing else {return false}
            return shared || (p.groupX==nil && abs(p.panel.frame.midX-owner.ballX)<315)
        }
        func ahead(_ p:PetView)->CGFloat {(p.panel.frame.midX-owner.ballX)*direction}
        let forward=candidates.filter{ahead($0)>12 && ahead($0)<space-45}.min{ahead($0)<ahead($1)}
        if let receiver=forward {
            let lead=receiver.contactDistance+receiver.bounds.width*0.48
            owner.passBall(to:receiver,travel:min(space-12,ahead(receiver)+lead))
        } else if let chaser=candidates.filter({ahead($0)<=12 && ahead($0) > (shared ? -550:-315)}).max(by:{ahead($0)<ahead($1)}) {
            // A loose touch gives the closest trailing pet a chance to overtake.
            owner.passBall(to:chaser,travel:min(space-12,max(115,chaser.bounds.width*1.45)))
        }
    }
    func game(_ dt:CGFloat){
        age+=dt
        guard let area=(team[0].panel.screen ?? NSScreen.main)?.visibleFrame else {finish();return}
        let w=team.map{$0.bounds.width}.max()!
        let size=Soccer.ball
        if stage==0 {
            for (order,i) in route.enumerated() where age>=CGFloat(order)*0.55 {
                team[i].groupX=kickoff[i]
            }
            if age>40 {finish();return}
            guard age>=1.1 && gathered else {return}
            let first=team[route[0]]
            ball=first.makeBall(first.panel.frame.midX,first.panel.frame.minY)
            passX=first.panel.frame.midX;passBase=first.panel.frame.minY
            stage=1;age=0
        }
        guard let ball=ball else {return}
        let first=team[route[0]]
        if stage==1 {
            let pass=min(route.count-2,Int(age/1.42))
            let t=age-CGFloat(pass)*1.42
            let a=team[route[pass]], b=team[route[pass+1]]
            let sign:CGFloat=route[pass+1]>route[pass] ? 1:-1
            let u=min(1,max(0,(t-0.53)/0.89))
            // Turn the ball across the receiving paws before redirecting it.
            let incoming:CGFloat=pass==0 ? 0:(route[pass-1]>route[pass] ? 1:-1)
            let carry=incoming+(sign-incoming)*ease(t/0.5)
            let from=a.panel.frame.midX+carry*a.contactDistance
            let to=b.panel.frame.midX-sign*b.contactDistance
            let x=from+(to-from)*(1-pow(1-u,1.45))
            let y=a.panel.frame.minY*(1-u)+b.panel.frame.minY*u
            let arc=w*0.39*sin(.pi*u)
            passX=x;passBase=y
            first.placeBall(ball,x,y+arc)
            first.spinner.eulerAngles.z = -x/size*2
            for p in team {
                p.watch=p===a ? sign*1.08:(x>p.panel.frame.midX ? 1.08:-1.08)
                if p===a && t>0.29 && t<0.84 {p.strike(sign,t-0.53)}
                if p===b && t>1.18 {p.strike(-sign,t-1.42)}
            }
            if age>=CGFloat(route.count-1)*1.42 {
                stage=2;age=0
                // Start the live attack from the last back pass.
                let leader=team[route.last!]
                leader.clearToy()
                leader.toy=ball
                leader.spinner=first.spinner
                leader.kickSide=side
                leader.flight=1
                leader.ballX=passX
                leader.launchX=passX
                leader.ballBase=passBase
                leader.tap=1
                leader.roll=0
                leader.pitch(area)
                leader.groupX=leader.panel.frame.midX
            }
        } else if stage==2 {
            if let carrier=team.first(where:{$0.toy===ball}) {
                for p in team where p !== carrier {
                    p.watch=carrier.ballX>p.panel.frame.midX ? 1.05:-1.05
                }
            } else {
                for p in team {p.groupX=p.panel.frame.midX;p.love=1;p.watch=0}
                stage=3;age=0
            }
        } else if age>1.2 {finish()}
    }
}
extension PetView {
    var available:Bool { !following && !paused && !pressed && action == .auto && toy==nil && visitor==nil && meal==0 && love==0 }
}

enum Interest:String {
    case bird="Chasing birds", butterfly="Chasing a butterfly", ball="Playing soccer"
}
extension Family {
    struct Sight {
        let id:ObjectIdentifier
        let point:CGPoint
        let kind:Interest
        let host:PetView?
    }
    func noticePlay(_ dt:CGFloat){
        if team.count==3 {return}
        var sights=[Sight]()
        if flock.enabled {
            for b in flock.birds where b.motion == .flying {
                sights.append(Sight(id:ObjectIdentifier(b),point:b.pos,kind:.bird,host:nil))
            }
        }
        for p in pets where enabled(p.species) {
            if let b=p.visitor,b.age<11.5 {
                sights.append(Sight(id:ObjectIdentifier(b),point:CGPoint(x:b.panel.frame.midX,y:b.panel.frame.midY),kind:.butterfly,host:p))
            }
            if let ball=p.toy,p.shot<0 {
                sights.append(Sight(id:ObjectIdentifier(ball),point:CGPoint(x:p.ballX,y:ball.frame.midY),kind:.ball,host:p))
            }
        }
        if sights.isEmpty {
            for p in pets where p.focus != nil {
                p.rest=max(p.rest,p.last+0.38)
                p.focus=nil
                p.playX=nil
                p.pursuing=false
            }
            return
        }
        var groups=[ObjectIdentifier:[PetView]]()
        for p in pets {
            guard enabled(p.species),p.available,p.duckGoal==nil,p.groupX==nil,p.napTime==0,!p.dozing else {p.focus=nil;p.playX=nil;continue}
            let frame=p.panel.frame
            var screen:NSRect?
            var best:Sight?
            var score=CGFloat.infinity
            for sight in sights {
                let dx=abs(sight.point.x-frame.midX)
                let dy=max(0,sight.point.y-frame.maxY)
                let known=p.focus==sight.id
                let range:CGFloat=known ? 440:315
                guard dx<range,dy<(known ? 226:155) else {continue}
                if screen==nil {screen=p.panel.screen?.frame}
                guard screen?.contains(sight.point)==true else {continue}
                let cost=dx+dy*1.2-(known ? 188:0)-(sight.kind == .bird ? 0:95)
                if cost<score {best=sight;score=cost}
            }
            guard let best=best else {
                if p.focus != nil {p.rest=max(p.rest,p.last+0.38)}
                p.focus=nil;p.playX=nil
                continue
            }
            if p.focus != best.id {
                p.nextLeap=max(p.last+0.48,min(p.nextLeap,p.last+1.2))
                p.pursuing=false
                p.playX=frame.midX
                p.playSide=p.panel.frame.midX<best.point.x ? -1:1
            }
            p.focus=best.id
            groups[best.id,default:[]].append(p)
        }
        for sight in sights {
            guard let viewers=groups[sight.id] else {continue}
            let x=sight.point.x
            var occupied=[(CGFloat,CGFloat)]()
            if let host=sight.host {occupied.append((host.panel.frame.midX,host.bounds.width))}
            for p in viewers.sorted(by:{$0.panel.frame.midX<$1.panel.frame.midX}) {
                let dx=x-p.panel.frame.midX
                let w=p.bounds.width
                guard let area=p.panel.screen?.visibleFrame else {continue}
                if sight.kind == .ball {
                    // Stay open for a pass instead of shadowing the dribbler.
                    p.playX=p.panel.frame.midX
                    p.interest = .ball
                    p.playLook=0.33*tanh(dx/w)
                    continue
                }
                let pad=w*0.52
                let prior=p.playX ?? p.panel.frame.midX
                func cost(_ target:CGFloat)->CGFloat {
                    let overlap=occupied.reduce(CGFloat(0)) {sum,item in
                        sum+max(0,(item.1+w)*0.44-abs(target-item.0))
                    }
                    let sidePenalty:CGFloat=(target-x)*p.playSide<0 ? w*0.95:0
                    return overlap*5+abs(target-x)+abs(target-prior)*0.48+sidePenalty
                }
                var goal=x,bestCost=CGFloat.infinity
                for offset in [-pad,pad,-pad-w,pad+w,-pad-160,pad+160] {
                    let candidate=max(area.minX+w/2,min(area.maxX-w/2,x+offset))
                    let value=cost(candidate)
                    if value<bestCost {goal=candidate;bestCost=value}
                }
                occupied.append((goal,w))
                let previous=p.playX ?? goal
                let follow=(goal-previous)*(1-exp(-dt*6))
                let limit=dt*max(210,w*3.2)
                p.playX=previous+max(-limit,min(limit,follow))
                p.interest=sight.kind
                p.playLook=0.33*tanh(dx/w)
                if p.jumpAge>0.75 && abs(dx)<w*0.63 && p.last>p.nextLeap && p.seated<0.1 && p.hop>=1.23 {
                    p.jumpAge=0;p.nextLeap=p.last+1.5
                }

            }
        }
    }
}
