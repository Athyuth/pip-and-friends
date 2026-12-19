import Cocoa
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
    check(pets.map{$0.pet.joints.count} == [17,0,0],"only Pip has elephant bones")
    flock.set(false)
    family.setVisible(0)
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
    let pip=pets[0]
    let weights=pip.pet.root.childNodes.compactMap{$0.skinner?.boneWeights}.first
    check(weights?.dataOffset==0 && weights?.dataStride==16 && weights?.componentsPerVector==4,
          "Pip uses four packed bone weights per vertex")
    pip.toss()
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
        p.toss()
        var hit=false
        for _ in 0..<2400 {
            advance()
            if p.shot>=0 {hit=true}
            if p.toy==nil {break}
        }
        check(hit && p.toy==nil && p.goalWindow==nil,"pet \(p.species) scores and cleans up")
    }
    family.show(3)
    family.start(manual:true)
    var passed=false
    for _ in 0..<2700 {
        advance()
        if family.stage==1 && family.ball != nil {passed=true}
        if family.team.isEmpty {break}
    }
    check(passed && family.team.isEmpty && family.ball==nil,"shared soccer completes")
    family.social(.tag,manual:true)
    var ran=false
    for _ in 0..<3600 {
        advance()
        if family.stage==2 {ran=true}
        if family.team.isEmpty {break}
    }
    check(ran && family.stage==3 && family.team.isEmpty,"chase completes without timing out")
    family.social(.nap,manual:true)
    family.napLength=10
    var nested=false
    for _ in 0..<3600 {
        advance()
        if family.nest != nil {nested=true}
        if family.team.isEmpty {break}
    }
    check(nested && family.nest==nil && family.team.isEmpty && pets[1].companion?.root.parent === pets[1].pet.scene.rootNode,"cuddle and wake restore the kitten")
}
