import Cocoa
import ServiceManagement
import SceneKit

func runChecks(){
    precondition(Bundle.main.bundleIdentifier=="local.pip.motiontests")
    UserDefaults.standard.removePersistentDomain(forName:"local.pip.motiontests")
    if CommandLine.arguments.contains("--overload") {
        let meter=MacLoad()
        _=meter.cpu()
        family.launch()
        family.show(3)
        family.flock.set(true)
        family.loadGuard.start()
        DispatchQueue.main.asyncAfter(deadline:.now()+1) {
            print("Mac utilization CPU",meter.cpu() as Any,"GPU",meter.gpu(ProcessInfo.processInfo.systemUptime) as Any)
            for i in 0...3 {family.loadGuard.sample(cpu:12,gpu:91,now:Double(i))}
            precondition(family.loadGuard.exiting && family.animationTimer==nil)
            print("PASS automatic shutdown began")
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+6){exit(1)}
        NSApp.run()
        return
    }
    family.launch()
    family.show(3)
    let dashboard=family.dashboard
    let switches=dashboard.view.subviews.compactMap{$0 as? NSSwitch}
    dashboard.viewWillAppear()
    precondition(switches.count==1 && switches[0].action != nil && dashboard.view.bounds.contains(switches[0].frame))
    precondition((switches[0].state == .on) == (SMAppService.mainApp.status == .enabled))
    dashboard.viewDidDisappear()
    let pets=family.pets
    let flock=family.flock
    let clock=ProcessInfo.processInfo
    let interval=1.0/60
    let area=NSScreen.main!.visibleFrame
    if let i=CommandLine.arguments.firstIndex(of:"--render") {
        let dir=URL(fileURLWithPath:CommandLine.arguments[i+1])
        let toy=pets[0].makeBall(area.midX,area.minY)
        for (i,v) in (pets.map{$0 as SCNView}+[toy.contentView as! SCNView]).enumerated() {
            let img=v.snapshot()
            let rep=NSBitmapImageRep(data:img.tiffRepresentation!)!
            try! rep.representation(using:.png,properties:[:])!.write(to:dir.appendingPathComponent("pose-\(i).png"))
        }
    }
    func advance(){
        autoreleasepool {
            family.last=clock.systemUptime-interval
            for p in pets {p.last=family.last}
            family.tick()
        }
    }
    if CommandLine.arguments.contains("--bench") {
        family.next=Double.infinity
        for p in pets {
            p.nextVisit=Double.infinity;p.nextMatch=Double.infinity;p.nextStop=Double.infinity
            p.rest=0
        }
        for n in [3,0] {
            flock.set(n>0)
            for _ in 0..<60 {advance()}
            var times=[Double]()
            for _ in 0..<5 {
                let start=clock.systemUptime
                for _ in 0..<120 {advance()}
                times.append((clock.systemUptime-start)*1000/120)
            }
            print("3 pets + \(n) birds, median ms/tick",times.sorted()[2],times)
        }
        exit(0)
    }
    func check(_ result:Bool,_ message:String){
        if !result {
            FileHandle.standardError.write(Data("FAIL \(message)\n".utf8))
            exit(1)
        }
        print("PASS",message)
    }
    func frames(_ count:Int){
        for _ in 0..<count {advance()}
    }
    var limit=LoadLimit()
    for t in 0...5 {
        check(!limit.reached(cpu:t%2==0 ? 99:85,gpu:t%2==1 ? 99:85,now:Double(t)),"ignore alternating spikes at second \(t)")
    }
    for t in 6...8 {_=limit.reached(cpu:95,gpu:nil,now:Double(t))}
    check(!limit.reached(cpu:95,gpu:nil,now:20),"gap resets the overload timer")
    for t in 21...22 {_=limit.reached(cpu:95,gpu:nil,now:Double(t))}
    check(limit.reached(cpu:95,gpu:nil,now:23),"sustained CPU usage triggers without a GPU reading")
    check(meshCounts(Data(count:3),stride:64)==nil && meshCounts(Data(count:8),stride:40)==nil,"incomplete geometry buffers rejected")
    family.setDisplaysAsleep(true)
    check(family.animationTimer==nil,"display sleep suspends animation")
    family.setDisplaysAsleep(false)
    check(family.animationTimer?.isValid==true,"display wake restores timer")
    var gpu=LoadLimit()
    for i in 0...2 {_=gpu.reached(cpu:nil,gpu:99,now:Double(i))}
    check(!gpu.reached(cpu:nil,gpu:nil,now:3),"missing GPU sample cancels a pending shutdown")
    for i in 4...6 {_=gpu.reached(cpu:nil,gpu:99,now:Double(i))}
    check(gpu.reached(cpu:nil,gpu:99,now:7),"sustained GPU load triggers without CPU samples")
    check(pets.map{$0.pet.joints.count} == [17,0,0],"only Pip has elephant bones")
    flock.set(false)
    family.setVisible(0)
    let pond=family.meadow.pond
    frames(12)
    check(pond.enabled && pond.count==3 && family.meadow.panel.isVisible,"pond can run on its own")
    pond.resize(6)
    pond.walk(true)
    frames(155)
    check(pond.count==5 && pond.walking && pond.root.position.x<125,"five ducklings stay near left bank")
    pond.feed()
    check(pond.status=="Nibbling peas","duck feeding")
    pond.resize(0)
    check(pond.count==1,"duck count lower limit")
    pond.walk(false)
    pond.resize(3)
    let field=CGRect(x:0,y:0,width:1280,height:240)
    let dock=CGRect(x:410,y:0,width:460,height:72)
    var clockTime=family.meadow.time
    func walkFrames(_ frames:Int) {
        for _ in 0..<frames {
            clockTime+=0.05
            pond.update(time:clockTime,frame:field,dock:dock,ground:0,padding:22)
        }
    }
    walkFrames(180)
    check(pond.positions.allSatisfy{$0<226},"swim command brings the flock back")
    for _ in 0..<520 {
        walkFrames(1)
        if pond.positions.allSatisfy({$0>320}) {break}
    }
    check(pond.positions.allSatisfy{$0>320},"automatic walk leaves the pond")
    var farthest:CGFloat=0
    for _ in 0..<600 {
        walkFrames(1)
        farthest=max(farthest,pond.positions.max()!)
        if !pond.walking {break}
    }
    check(farthest>880 && !pond.walking && pond.positions.allSatisfy{$0<226},"ducklings cross the Dock and return to the pond")
    pond.walk(true)
    walkFrames(170)
    check(pond.positions.allSatisfy{$0>640},"manual walk crosses the middle of the screen")
    pond.walk(false)
    walkFrames(200)
    check(pond.positions.allSatisfy{$0<226},"manual recall during a walk")
    for p in pets {
        let outing=Pond()
        outing.set(true)
        outing.walk(true)
        let w=p.bounds.width
        p.panel.setFrameOrigin(CGPoint(x:540-w/2,y:0))
        var chased=false,led=false
        for i in 0..<250 {
            outing.update(time:CGFloat(i)*0.05,frame:field,dock:.null,ground:0,padding:22,friends:[p])
            guard let target=p.duckGoal else {continue}
            let x=p.panel.frame.midX
            if target<x-10 {chased=true}
            if target>x+50 {led=true}
            p.panel.setFrameOrigin(CGPoint(x:x-w/2+max(-4,min(4,target-x)),y:0))
            if led && outing.positions.last!>575 {break}
        }
        let line=outing.positions
        check(led && (p.species==0 || chased) && line.last!>575 && line.last!<p.panel.frame.midX &&
              zip(line,line.dropFirst()).allSatisfy{$1-$0>28},"ducklings trail pet \(p.species) in order after meeting")
        outing.walk(false)
        check(p.duckGoal==nil,"recall releases pet \(p.species)")
        p.jumpAge=2
    }
    pond.set(false)
    check(family.animationTimer==nil && !family.meadow.panel.isVisible,"hide all suspends animation")
    flock.set(true)
    check(family.animationTimer?.isValid==true,"birds alone restart animation")
    flock.resize(7)
    frames(20)
    check(flock.birds.count==6,"six independent birds")
    flock.resize(0)
    family.setVisible(7)
    for (i,p) in pets.enumerated(){
        p.panel.setFrameOrigin(NSPoint(x:area.midX+CGFloat(i-1)*125-p.bounds.width/2,y:area.minY))
        p.nextMatch=Double.infinity;p.nextVisit=Double.infinity
        p.soundEnabled=false
    }
    let bird=flock.birds[0]
    bird.pos=CGPoint(x:area.midX,y:area.minY+115)
    family.noticePlay(interval)
    check(pets.allSatisfy{$0.focus==ObjectIdentifier(bird)},"all three can chase the same bird")
    flock.set(false)
    family.noticePlay(interval)
    check(pets.allSatisfy{$0.focus==nil && $0.playX==nil && !$0.pursuing},"hide flock releases every chase target")
    let pip=pets[0]
    let weights=pip.pet.root.childNodes.compactMap{$0.skinner?.boneWeights}.first
    check(weights?.dataOffset==0 && weights?.dataStride==16 && weights?.componentsPerVector==4,
          "Pip uses four packed bone weights per vertex")
    func verifyTrunkLengths(){
        var last=V()
        for (i,length) in [hypot(0.19,0.81),hypot(0.39,0.525),hypot(0.17,0.495)].enumerated() {
            let a=pip.pet.joints[8+i].position
            precondition(abs(hypot(a.x-last.x,hypot(a.y-last.y,a.z-last.z))-CGFloat(length))<0.001)
            last=a
        }
    }
    for frame in 0...40 {
        let t=CGFloat(frame)/40
        pip.pet.pose(0,0,0,1.15,0,false)
        pip.pet.bendNose()
        pip.pet.sweepBall(1,t,1-t,t)
        verifyTrunkLengths()
    }
    pip.panel.setFrameOrigin(CGPoint(x:area.maxX-pip.bounds.width,y:area.minY))
    pip.toss()
    check(pip.kickSide<0,"hidden pond permits a left goal")
    pond.set(true)
    check(pip.kickSide>0 && pip.goalWindow?.frame.maxX==area.maxX,"showing the pond clears an existing left goal")
    pip.pausePet(NSMenuItem())
    check(pip.paused && pip.toy==nil && pip.goalWindow==nil,"pause stops the ball and removes the net")
    pip.pausePet(NSMenuItem())
    family.social(.tag,manual:true)
    family.resizeGroup(12)
    check(family.team.isEmpty && pets.allSatisfy{$0.groupX==nil},"resize cancels stale chase targets")
    family.resizeGroup(-12)
    for p in pets {
        p.visit()
        p.visitor?.age=9.95
        frames(32)
        p.feed()
        check(p.visitor==nil && p.meal>0,"butterfly to feeding transition for pet \(p.species)")
        p.meal=0
    }
    for p in pets {
        family.show(p.species)
        p.panel.setFrameOrigin(CGPoint(x:area.maxX-p.bounds.width,y:area.minY))
        p.toss()
        check(p.kickSide>0 && p.goalWindow?.frame.maxX==area.maxX,"right goal for pet \(p.species) near the post")
        var hit=false
        for _ in 0..<2400 {
            advance()
            if p.shot>=0 {hit=true}
            if p.toy==nil {break}
        }
        check(hit && p.toy==nil && p.goalWindow==nil,"pet \(p.species) scores and cleans up")
    }
    for p in pets {
        family.show(p.species)
        p.panel.setFrameOrigin(CGPoint(x:area.midX-p.bounds.width/2,y:area.minY))
        p.toss()
        var touches=0,paused=false,leapt=false
        var previous=p.tap
        for _ in 0..<3600 {
            advance()
            if p.tap<previous {
                touches+=1
                let gap=(p.ballX-p.panel.frame.midX)*p.kickSide-p.contactDistance
                precondition(abs(gap)<4)
            }
            previous=p.tap
            if touches>0 && p.tap<0.18 && abs(p.velocity)<0.1 {paused=true}
            if let c=p.companion,c.leap>0.3 {leapt=true}
            if p.toy==nil {break}
        }
        check(touches>=2 && paused && p.toy==nil && (p.species==0 || leapt),"pet \(p.species) pauses and makes repeated contacts before scoring")
    }
    family.show(3)
    family.start(manual:true)
    check(family.side>0,"group soccer aims away from the pond")
    var passed=false,dribbled=false
    var carriers=[Int]()
    var net:NSPanel?
    var parallel=false
    for _ in 0..<2700 {
        advance()
        if family.stage==1 && family.ball != nil {passed=true}
        if family.stage==2,let owner=pets.first(where:{$0.toy != nil}) {
            if owner.tap<0.2 {dribbled=true}
            if carriers.last != owner.species {carriers.append(owner.species)}
            if net==nil {net=owner.goalWindow}
            precondition(owner.toy===family.ball && owner.goalWindow===net)
            if pets.allSatisfy({abs($0.velocity)>0.3}) {parallel=true}
        }
        if family.team.isEmpty {break}
    }
    check(Set(carriers).count==3 && carriers.count>=4 && !parallel,"all three receive the same ball and a trailing teammate takes over")
    check(passed && dribbled && family.team.isEmpty && family.ball==nil && pets.allSatisfy{$0.toy==nil && $0.goalWindow==nil},"shared soccer completes")
    family.show(3)
    pip.toss()
    let original=pip.toy
    for _ in 0..<600 {
        advance()
        if pip.toy==nil {break}
    }
    check(pets[2].toy===original && pets[2].handoffs==1 && pip.toy==nil,"nearby puppy receives Pip’s individual pass")
    pets[2].clearToy()
    pond.set(false)
    family.social(.tag,manual:true)
    var ran=false
    for _ in 0..<3600 {
        advance()
        if family.stage==2 {ran=true}
        if family.team.isEmpty {break}
    }
    check(ran && family.stage==3 && family.team.isEmpty,"chase completes without timing out")
    for p in pets {
        let sleep=NSMenuItem()
        sleep.tag=PetView.Action.sleep.rawValue
        p.performAction(sleep)
    }
    frames(320)
    check(pets.allSatisfy{$0.asleep>=1},"all pets settle to sleep")
    check(pip.bellyRest>0.95 && pip.pet.head.position.y<1.2 && pip.pet.legs[0].eulerAngles.x>1,"Pip settles belly down with his hind legs back")
    verifyTrunkLengths()
    let oldPhase=pets[1].companion!.t
    frames(60)
    let elapsed=pets[1].companion!.t-oldPhase
    check((0.93...1.12).contains(elapsed),"reduced sleeping updates preserve breathing speed")
    pond.set(true)
    frames(1200)
    check(pond.sleepers==3 && pond.nesting,"ducklings sleep beside a resting Pip")
    pets[0].petMe()
    frames(64)
    check(pond.sliding && pond.sleepers==0,"solo wake starts the trunk slide")
    pond.walk(false)
    frames(60)
    check(!pond.nesting && !pond.sliding && pond.sleepers==0,"Swim interrupts a slide and restores the rider")
    // Give the parade a full stretch of grass regardless of where tag ended.
    for (i,p) in pets.enumerated(){
        let x=area.minX+area.width*0.68+CGFloat(i-1)*65
        p.panel.setFrameOrigin(CGPoint(x:x-p.bounds.width/2,y:area.minY))
    }
    family.social(.nap,manual:true)
    check(family.hugging,"Cuddle always selects the close group pose")
    family.napLength=20
    var nested=false,joined=false,hugged=false,released=false
    var stages=[Int]()
    var slid=false,landed=false
    var leader:CGFloat?
    for _ in 0..<3600 {
        advance()
        if pond.waking {
            if stages.last != pond.sleepers {stages.append(pond.sleepers)}
            if pond.sliding {slid=true}
            if slid && !pond.sliding {landed=true}
            leader=pond.positions.first
        } else if let x=leader {
            check(pond.positions[0]<=x+1,"leader keeps moving toward pond after hop")
            leader=nil
        }
        if family.nest != nil {
            nested=true
            if pip.snuggle>0 {verifyTrunkLengths()}
            if pip.snuggle==1 {hugged=true}
            if hugged && pip.snuggle==0 {released=true}
            if pond.sleepers==3 {joined=true}
        }
        if family.team.isEmpty {break}
    }
    check(hugged && released,"Pip wraps and releases the kitten without stretching his trunk")
    check(stages.suffix(3)==[2,1,0] && slid && landed && !pond.sliding,"sequential wake, trunk slide and hop")
    check(joined && !pond.nesting && pond.sleepers==0,"ducklings join and leave the group nap")
    check(pond.escorting,"Pip takes over after the wake-up")
    var parade=false,splashed=false
    for _ in 0..<Int(60*(15+area.width/42)) {
        advance()
        if !pond.escorting {break}
        let line=pond.positions
        let pipX=pets[0].panel.frame.midX-family.meadow.panel.frame.minX
        if line[0]>pipX && line[0]>310 && zip(line,line.dropFirst()).allSatisfy({$1-$0>28}) {
            parade=true
        }
        if pond.spraying {
            precondition(line.allSatisfy{$0<226})
            splashed=true
        }
    }
    check(parade,"Pip walks ahead of the ducklings in single file")
    check(splashed && !pond.spraying && !pond.escorting && pets[0].duckGoal==nil && pets[0].shower==nil,
          "Pip sprays the swimmers and returns to roaming")
    check(nested && family.nest==nil && family.team.isEmpty && pets[1].companion?.root.parent === pets[1].pet.scene.rootNode,"cuddle and wake restore the kitten")
}
