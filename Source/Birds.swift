import Cocoa
import SceneKit

private func floating(_ w:CGFloat,_ h:CGFloat)->NSPanel {
    let p=NSPanel(contentRect:NSRect(x:0,y:0,width:w,height:h),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    p.isOpaque=false;p.backgroundColor = .clear;p.hasShadow=false;p.level = .floating
    p.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
    p.ignoresMouseEvents=true
    return p
}

final class Twig:NSView {
    var amount:CGFloat=0
    static func height(_ x:CGFloat)->CGFloat {
        46+4.2*sin((x-35)/32)+1.4*cos(x/14)+0.027*(x-136)
    }
    override func draw(_ rect:NSRect){
        func stroke(_ p:CGPoint,_ q:CGPoint,_ width:CGFloat,_ tint:Int,_ alpha:CGFloat){
            let path=NSBezierPath()
            path.move(to:p);path.line(to:q);path.lineCapStyle = .round
            path.lineWidth=width;color(tint).withAlphaComponent(alpha).setStroke();path.stroke()
        }
        func local(_ x:CGFloat,_ y:CGFloat,_ angle:CGFloat,_ scale:CGFloat,_ draw:()->Void){
            guard scale>0 else {return}
            NSGraphicsContext.saveGraphicsState()
            let tr=NSAffineTransform()
            tr.translateX(by:x,yBy:y);tr.rotate(byDegrees:angle);tr.scale(by:scale);tr.concat()
            draw()
            NSGraphicsContext.restoreGraphicsState()
        }
        func leaf(_ x:CGFloat,_ y:CGFloat,_ angle:CGFloat,_ scale:CGFloat,_ light:Bool){
            local(x,y,angle,scale){
                let path=NSBezierPath()
                path.move(to:.zero)
                path.curve(to:CGPoint(x:20,y:2),controlPoint1:CGPoint(x:5,y:9),controlPoint2:CGPoint(x:13,y:6))
                path.curve(to:.zero,controlPoint1:CGPoint(x:12,y:-6),controlPoint2:CGPoint(x:7,y:-6))
                NSGradient(starting:color(light ? 0x548535:0x266b4a),ending:color(light ? 0xd7ed74:0x94cf57))?.draw(in:path,angle:60)
                stroke(.zero,CGPoint(x:15,y:1),0.71,0xe3f7a4,0.63)
            }
        }
        func flower(_ x:CGFloat,_ y:CGFloat,_ scale:CGFloat){
            local(x,y,x,scale){
                for j in 0..<5 {
                    local(0,0,CGFloat(j)*72,1){
                        color(j%2==0 ? 0xffbed1:0xffe1de).setFill()
                        NSBezierPath(ovalIn:NSRect(x:-2.5,y:0,width:5,height:6.7)).fill()
                    }
                }
                color(0xffae38).setFill()
                NSBezierPath(ovalIn:NSRect(x:-2.3,y:-2.3,width:4.6,height:4.6)).fill()
            }
        }
        for layer in 0..<4 {
            for i in 0..<120 {
                let x=CGFloat(16+i*2)
                let k=ease((amount-0.25*x/256-0.29*abs(sin(x*23)))/0.46)
                if k==0 {continue}
                let drift=1-k
                let width=1.45+6.7*min(1,sin(.pi*CGFloat(i)/120)*1.6)+0.66*sin(x/7)
                let off=width*[0,0.071,0.239,0.35][layer]
                let dx=drift*17*cos(x*3)
                let dy=off+drift*36*sin(x*5)
                let p=CGPoint(x:x+dx,y:Self.height(x)+dy)
                let q=CGPoint(x:x+2+dx,y:Self.height(x+2)+dy)
                let size=width*[1,0.78,0.31,0.09][layer]
                stroke(p,q,size*(0.23+0.77*k),[0x563325,0x94522e,0xc17b45,0xf3bc72][layer],k)
            }
        }
        for (i,x) in [CGFloat(41),84,112,151,185,222,240].enumerated(){
            let a:CGFloat=[146,-131,74,-58,-118,51,-26][i]
            let growth=ease((amount-0.44-0.14*sin(x))/0.38)
            local(CGFloat(x),Self.height(CGFloat(x)),a,growth){
                stroke(.zero,CGPoint(x:11,y:1),3,0x744028,1)
                stroke(CGPoint(x:10,y:1),CGPoint(x:21,y:6),1.7,0x8c512a,1)
                let s=ease((amount-0.64-0.07*cos(x))/0.27)
                leaf(7,1,-34,s*0.91,false)
                leaf(14,3,73,s*0.72,true)
                leaf(19,5,17,s*0.86,i%2==0)
                if i%2==0 {flower(15,2,s*0.92)}
            }
        }
        for x:CGFloat in [36,103,167,227] {
            let s=ease((amount-0.71)/0.28)
            leaf(x,Self.height(x),-60,s*0.82,false)
            leaf(x,Self.height(x),-112,s*0.66,true)
            flower(x,Self.height(x)+1,s*0.72)
        }
    }
}
final class Finch:SCNView {
    let panel=floating(40,40),body=Node()
    var wings=[Node]()
    var pos=CGPoint.zero,velocity=CGPoint.zero
    var turn:CGFloat=0
    enum Motion {case flying, approaching, resting, leaving}
    var motion=Motion.flying
    var since:CGFloat=0, nextRest:CGFloat=0, wake:CGFloat=0
    var sweep:CGFloat?
    var playStart:CGFloat=0
    func disengage(){
        sweep=nil
    }
    var approach:CGPoint?
    let phase=CGFloat.random(in:0...6.28)
    let tempo=CGFloat.random(in:0.94...1.06)
    weak var sleeper:PetView?
    var departure=CGPoint.zero
    var perched=false
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
    override func mouseDown(with event:NSEvent){family.flock.command(1,player:self)}
    func setup(_ i:Int){
        panel.contentView=self
        panel.ignoresMouseEvents=false
        backgroundColor = .clear;scene=SCNScene();autoenablesDefaultLighting=true
        antialiasingMode = .multisampling4X
        let cam=joint(scene!.rootNode,0,0,6)
        cam.camera=SCNCamera();cam.camera!.usesOrthographicProjection=true
        cam.camera!.orthographicScale=2
        pointOfView=cam
        scene!.rootNode.addChildNode(body)
        let blue=[0x299fea,0x43c4ed,0x518beb][i%3]
        ball(body,0,-0.18,0,0.84,0.79,0.92,blue)
        ball(body,0,-0.34,0.36,0.68,0.61,0.66,0xe3f8ff)
        ball(body,0,0.47,0.23,0.82,0.75,0.79,blue)
        ball(body,0,0.98,-0.02,0.15,0.48,0.15,blue).eulerAngles.x = -0.64
        ball(body,0,0.31,1.04,0.26,0.143,0.31,0xffae26)
        for s:CGFloat in [-1,1] {
            ball(body,s*0.339,0.55,0.938,0.122,0.17,0.095,0x18253c)
            ball(body,s*0.339-0.027,0.61,1.018,0.044,0.048,0.03,0xffffff)
            ball(body,s*0.29,-0.949,0.14,0.14,0.098,0.25,0xf99829)
            ball(body,s*0.18,0.06,-0.97,0.22,0.16,0.65,0x1d70cc).eulerAngles.x=0.29
            let wing=joint(body,s*0.64,0,0)
            wings.append(wing)
            ball(wing,s*0.47,0,-0.14,0.612,0.234,0.406,0x1b7fdb)
            ball(wing,s*0.57,0,-0.38,0.52,0.16,0.26,blue)
        }
    }
    func fly(_ goal:CGPoint,_ dt:CGFloat,_ t:CGFloat,_ landing:CGFloat){
        // Critically damped pursuit with bounded speed during long cross-screen dives.
        if landing==1 && abs(goal.x-pos.x)<0.03 && abs(goal.y-pos.y)<0.03 &&
            abs(velocity.x)+abs(velocity.y)<0.08 && abs(turn)<0.003 {return}
        let rate:CGFloat=7+6*landing
        let decay=exp(-rate*dt)
        let dx=goal.x-pos.x,dy=goal.y-pos.y
        let ratio=min(1,520/(rate*max(1,hypot(dx,dy))))
        let vx=velocity.x,vy=velocity.y
        velocity.x=(vx+(rate*dx*ratio-vx)*rate*dt)*decay
        velocity.y=(vy+(rate*dy*ratio-vy)*rate*dt)*decay
        pos.x+=dx*ratio*(1-(1+rate*dt)*decay)+vx*dt*decay
        pos.y+=dy*ratio*(1-(1+rate*dt)*decay)+vy*dt*decay
        let a=1-exp(-6*dt)
        turn+=(tanh(velocity.x/122)*1.15-turn)*a
        let bank=0.19*tanh((velocity.x-vx)/max(0.001,dt)/680)
        body.eulerAngles=V(-0.24*tanh(velocity.y/190),turn,(0.045*sin(t*3)-bank)*(1-landing))
        let flap=(0.12+0.83*sin(t*24))*(1-landing)-1.12*landing
        wings[0].eulerAngles.z = -flap;wings[1].eulerAngles.z=flap
        let p=CGPoint(x:pos.x-20,y:pos.y-20)
        let aligned=CGPoint(x:p.x.rounded(),y:p.y.rounded())
        if panel.frame.origin != aligned {panel.setFrameOrigin(aligned)}
        pointOfView?.position=V((panel.frame.minX-p.x)*0.1,(panel.frame.minY-p.y)*0.1,6)
    }
}

final class Flock {
    let branch=floating(204,74),twig=Twig(frame:NSRect(x:0,y:0,width:204,height:74))
    private let slots:[CGFloat]=[117,193,79,155,231,41]
    var limit:Int {slots.count}
    private(set) var birds=[Finch]()
    var enabled = !UserDefaults.standard.bool(forKey:"birdsOff")
    var time:CGFloat=0,nextPlay:CGFloat=0,lastApproach:CGFloat = -10
    var label:String {
        if !enabled {return "Hidden"}
        let resting=birds.filter{$0.motion == .resting}.count
        let playing=birds.contains{$0.sweep != nil}
        if resting==birds.count {return "Resting"}
        if resting>0 {return "\(resting) resting · \(playing ? "Playing":"Flying")"}
        if playing {return "Playing tag"}
        return birds.contains{$0.motion == .approaching} ? "Landing":"Flying"
    }
    func launch(){
        branch.contentView=twig
        twig.bounds=NSRect(x:0,y:0,width:272,height:98)
        resize(UserDefaults.standard.object(forKey:"birdCount") as? Int ?? 3)
        set(enabled)
    }
    func resize(_ requested:Int){
        let count=max(1,min(limit,requested))
        while birds.count>count {
            let b=birds.removeLast()
            b.panel.orderOut(nil)
            b.panel.contentView=nil
        }
        while birds.count<count {
            let i=birds.count
            let b=Finch(frame:NSRect(x:0,y:0,width:40,height:40))
            b.setup(i)
            birds.append(b)
            b.nextRest=time+CGFloat.random(in:8...28)
            place(b,i,enabled)
        }
        UserDefaults.standard.set(count,forKey:"birdCount")
    }
    private func place(_ b:Finch,_ i:Int,_ on:Bool){
        guard let r=NSScreen.main?.visibleFrame else {return}
        let k=i%3
        b.pos=CGPoint(x:[r.minX-40,r.maxX+40,r.midX][k],y:[r.midY,r.midY+r.height*0.21,r.maxY+40][k])
        if i>=3 {b.pos.x+=k==2 ? r.width*0.25:0;b.pos.y-=k==2 ? 0:r.height*0.23}
        b.perched=false
        b.velocity = .zero
        b.panel.setFrameOrigin(b.pos)
        if on {b.panel.orderFrontRegardless()} else {b.panel.orderOut(nil)}
    }
    func set(_ on:Bool){
        enabled=on
        family.updateTimer()
        UserDefaults.standard.set(!on,forKey:"birdsOff")
        nextPlay=time+10
        lastApproach=time-10
        for (rank,b) in birds.shuffled().enumerated(){
            b.disengage()
            b.sleeper=nil
            b.motion = .flying
            b.nextRest=time+CGFloat.random(in:4...6)+CGFloat(rank)*12
        }
        branch.orderOut(nil);twig.amount=0
        for (i,b) in birds.enumerated(){place(b,i,on)}
    }
    func play(_ b:Finch){
        let xs=family.pets.filter{family.enabled($0.species) && $0.panel.screen==NSScreen.main}.map{$0.panel.frame.midX}
        guard !xs.isEmpty else {return}
        // Fly through the play area, never assign a bird to an individual pet.
        b.sweep=xs.reduce(0,+)/CGFloat(xs.count)
        b.playStart=time
    }
    func release(_ b:Finch,_ delay:CGFloat){
        b.disengage()
        if b.motion == .resting {
            b.departure=b.pos
            b.motion = .leaving
            b.since=time+delay
        } else if b.motion == .approaching {b.motion = .flying;b.sleeper=nil}
        b.nextRest=time+CGFloat.random(in:19...42)
    }
    func command(_ n:Int,player selected:Finch?=nil){
        if n==1 {
            if let b=selected ?? birds.filter({$0.motion == .flying && $0.sweep==nil}).randomElement() ?? birds.randomElement(){
                release(b,0);play(b)
            }
            nextPlay=time+6
            return
        }
        for (rank,b) in birds.shuffled().enumerated(){
            if n==0 {release(b,CGFloat(rank)*0.54)}
            else if b.motion != .resting && b.motion != .approaching {
                b.disengage()
                b.nextRest=time
            }
        }
    }
    func tick(_ dt:CGFloat,area:NSRect?,groundPet:PetView?){
        guard enabled,let r=area else {return}
        time+=dt
        let sleepers=family.pets.filter {
            $0.asleep>0.97 && family.enabled($0.species) && $0.panel.isVisible && $0.panel.screen==NSScreen.main &&
            !$0.pressed && !$0.paused
        }
        var free=sleepers.filter { pet in !birds.contains{$0.sleeper === pet} }
        if !free.isEmpty && time-lastApproach>3,
           let bird=birds.filter({$0.motion == .flying && $0.sweep==nil}).min(by:{$0.nextRest<$1.nextRest}) {
            bird.nextRest=min(bird.nextRest,time+1.2)
        }
        for b in birds {
            if b.sweep != nil && time-b.playStart>8 {b.disengage()}
            if let pet=b.sleeper,b.motion != .leaving,!sleepers.contains(where:{$0 === pet}) {
                release(b,0)
            }
            switch b.motion {
            case .flying:
                if time>=b.nextRest && time-lastApproach>=1.78 && b.sweep==nil {
                    if let pet=free.randomElement() {
                        b.sleeper=pet
                        free.removeAll{$0 === pet}
                        b.panel.orderFrontRegardless()
                    }
                    b.motion = .approaching;b.approach=b.pos;b.since=time;lastApproach=time
                }
            case .approaching:
                if time-b.since>=3.82 {
                    b.motion = .resting;b.perched=true
                    b.wake=time+CGFloat.random(in:13...30)
                }
            case .resting:
                if time>=b.wake {release(b,0)}
            case .leaving:
                if time-b.since>=2.25 {b.motion = .flying;b.perched=false;b.sleeper=nil}
            }
        }
        if time>=nextPlay {
            if let b=birds.filter({$0.motion == .flying && $0.nextRest>time+3 && $0.sweep==nil}).randomElement(){play(b)}
            nextPlay=time+CGFloat.random(in:5...11)
        }
        let occupied=birds.contains{$0.sleeper==nil && ($0.motion == .approaching || $0.motion == .resting || ($0.motion == .leaving && time-$0.since<0.24))}
        if occupied && !branch.isVisible {
            branch.orderFrontRegardless()
            for b in birds {b.panel.orderFrontRegardless()}
        }
        let origin=CGPoint(x:r.maxX-209,y:r.maxY-78)
        if occupied && branch.frame.origin != origin {branch.setFrameOrigin(origin)}
        let before=twig.amount
        twig.amount=occupied ? min(1,before+dt/2.4):max(0,before-dt/1.25)
        if before != twig.amount {twig.needsDisplay=true}
        if twig.amount==0 && branch.isVisible {branch.orderOut(nil)}
        for (i,b) in birds.enumerated(){
            // Each bird has its own horizontal range, rhythm and drifting altitude.
            let j=CGFloat(i)
            let t=time*b.tempo+b.phase
            if b.motion == .resting && b.sleeper==nil {
                let slot=slots[i]
                let perch=CGPoint(x:origin.x+slot*0.75,y:origin.y+Twig.height(slot)*74/98+13)
                b.fly(perch,dt,t,1)
                continue
            }
            let latitude:CGFloat=[0.33,0.62,0.49][i%3]
            let speed:CGFloat=[0.33,0.49,0.65][i%3]
            let path=t*speed+0.61*sin(0.34*t+j)
            var x=r.midX+r.width*(0.327*sin(path)+0.068*cos(t*0.73+j))
            var y=r.minY+r.height*(latitude+0.217*sin(t*(0.59+0.17*j)))+13*sin(t*2.1)
            var landing:CGFloat=0
            if let center=b.sweep {
                let age=time-b.playStart
                let enter=ease(age/2.15)*ease((8-age)/2.05)
                let sweep=center+min(285,r.width*0.24)*sin(age*0.79+j*2.1)
                x+=(sweep-x)*enter
                let floor=groundPet?.ground(at:x,r) ?? r.minY
                y+=(floor+119+33*sin(t*2.34)-y)*enter
            }
            let slot=slots[i]
            var px=origin.x+slot*0.75
            var py=origin.y+Twig.height(slot)*74/98+13
            if let pet=b.sleeper {
                let head=pet.companion?.head ?? pet.pet.head
                let top=pet.projectPoint(head.convertPosition(V(0,pet.species==0 ? 1.18:0.91,0),to:nil))
                px=pet.panel.frame.minX+top.x
                py=pet.panel.frame.minY+top.y+12
            }
            if b.motion == .approaching || b.motion == .resting {
                let travel=time-b.since
                if travel>=0 {
                    let from=b.approach ?? b.pos
                    let u=ease(travel/3.12)
                    x=from.x+(px-from.x)*u
                    y=from.y+(py-from.y)*u+sin(.pi*u)*min(64,abs(py-from.y)*0.28)
                    landing=ease((travel-2.94)/0.88)
                    b.perched=landing>=1
                }
            } else if b.motion == .leaving {
                let u=ease((time-b.since)/2.25)
                x=b.departure.x+(x-b.departure.x)*u
                y=b.departure.y+(y-b.departure.y)*u+(b.sleeper==nil ? 0:82*sin(.pi*u))
                landing=1-ease((time-b.since)/0.34)
                if u>=1 {b.perched=false}
            }
            b.fly(CGPoint(x:max(r.minX+20,min(r.maxX-20,x)),y:min(r.maxY-20,y)),dt,t,landing)
        }
    }
}

// Ground decorations share the pets' screen coordinates and never receive clicks.
final class Meadow {
    let pond=Pond()
    let panel=floating(1,1)
    let view=SCNView(frame:.zero)
    let world=SCNScene()
    var tufts=[Node](),petals=[Node]()
    var time:CGFloat=0, last:CGFloat = -1
    var surface=CGRect.null
    private var groundWidth:CGFloat=0
    init(){
        world.rootNode.addChildNode(pond.root)
        panel.level=NSWindow.Level(rawValue:NSWindow.Level.floating.rawValue-1)
        panel.contentView=view
        view.scene=world
        view.backgroundColor = .clear
        view.preferredFramesPerSecond=24
        view.antialiasingMode = .multisampling2X
        let cam=joint(world.rootNode,0,0,160)
        cam.camera=SCNCamera()
        cam.camera!.usesOrthographicProjection=true
        cam.camera!.zFar=300
        view.pointOfView=cam
        let sky=joint(world.rootNode,0,0,0)
        sky.light=SCNLight()
        sky.light!.type = .ambient
        sky.light!.intensity=720
        let sun=joint(world.rootNode,0,0,0)
        sun.light=SCNLight()
        sun.light!.type = .directional
        sun.light!.intensity=530
        sun.eulerAngles=V(-0.65,-0.42,0)
    }
    let bloom=[0xffb4ce,0xfff9de,0xffcf69,0xcabaff,0xff93ac]
    func plant(_ x:CGFloat){
        let root=joint(world.rootNode,x,0,0)
        tufts.append(root)
        var vertices=[V](),rgba=[Float]()
        func triangle(_ a:V,_ b:V,_ c:V,_ tint:Int){
            vertices += [a,b,c]
            let rgb=color(tint)
            for _ in 0..<3 {rgba += [pow(Float(rgb.redComponent),2.2),pow(Float(rgb.greenComponent),2.2),pow(Float(rgb.blueComponent),2.2),1]}
        }
        for layer in 0...2 {
            let z=CGFloat(layer)
            let shades=[[0x286f55,0x337f58],[0x51a563,0x6bb65c],[0x92cf67,0x75bc59]][layer]
            for i in 0..<34 {
                let a=CGFloat(i)*1.2-20
                let h=CGFloat.random(in:7...15)-z*2.4
                let lean=CGFloat.random(in:-4...5)
                let m=V(a+lean*0.26,h*0.54,z+0.15)
                let left=V(a-1.6,-5,z),right=V(a+1.6,-5,z)
                let tip=V(a+lean,h,z)
                triangle(left,right,m,shades[0])
                triangle(left,m,tip,shades[0])
                triangle(m,right,tip,shades[1])
            }
        }
        let colors=SCNGeometrySource(data:rgba.withUnsafeBytes{Data($0)},semantic:.color,vectorCount:vertices.count,usesFloatComponents:true,componentsPerVector:4,bytesPerComponent:4,dataOffset:0,dataStride:16)
        let geo=SCNGeometry(sources:[SCNGeometrySource(vertices:vertices),colors],elements:[SCNGeometryElement(indices:(0..<vertices.count).map{Int32($0)},primitiveType:.triangles)])
        let mat=SCNMaterial()
        mat.lightingModel = .constant
        mat.isDoubleSided=true
        geo.materials=[mat]
        root.geometry=geo
        if tufts.count%4==2 {
            let h=CGFloat.random(in:18...26)
            ball(root,0,h/2,0,0.85,h/2,0.75,0x358350)
            for side:CGFloat in [-1,1] {
                ball(root,side*3,h*0.54+side*1.6,0,2.2,5.3,1,side>0 ? 0x87c953:0x54ad61).eulerAngles.z = -side*0.88
            }
            if tufts.count%12 != 6 {
                let tint=bloom.randomElement()!
                for i in 0..<5 {
                    let a=CGFloat(i)*2 * .pi/5
                    ball(root,2.7*sin(a),h+2.7*cos(a),1,1.95,2.7,1.35,tint).eulerAngles.z = -a
                }
                ball(root,0,h,2,2,2,1.6,0xffaa38)
            }
        }
    }
    func tick(_ dt:CGFloat,_ pet:PetView,area frameArea:NSRect?){
        guard let area=frameArea else {
            if panel.isVisible {panel.orderOut(nil)}
            return
        }
        time+=dt
        guard time-last>=1/26 else {return}
        last=time
        let dock=pet.dock
        let floor=dock.isNull ? area.minY:dock.minY
        let frame=NSRect(x:area.minX,y:floor,width:area.width,height:140+max(0,(dock.isNull ? floor:dock.maxY)-floor))
        if frame != panel.frame || dock != surface || groundWidth != pet.bounds.width {
            groundWidth=pet.bounds.width
            surface=dock
            panel.setFrame(frame,display:false)
            let camera=view.pointOfView!
            camera.position=V(frame.width/2,frame.height/2,160)
            camera.camera!.orthographicScale=Double(frame.height/2)
            if tufts.count != Int(ceil(frame.width/40))+1 {
                for n in tufts+petals {n.removeFromParentNode()}
                tufts=[];petals=[]
                for i in 0...Int(ceil(frame.width/40)) {plant(CGFloat(i)*40)}
                for i in 0..<max(4,Int(frame.width/165)) {
                    petals.append(ball(world.rootNode,0,0,4,2.2,3.4,0.75,bloom[i%bloom.count]))
                }
            }
            for n in tufts {
                n.position.y=pet.ground(at:frame.minX+n.position.x,area)-floor
            }
        }
        if !panel.isVisible {panel.orderFrontRegardless()}
        pond.update(time:time,frame:frame,dock:dock,ground:0,padding:pet.bounds.width*0.26,
                    friends:family.pets.filter {family.enabled($0.species) && $0.panel.screen==pet.panel.screen})
        for n in tufts {
            let x=n.position.x
            n.eulerAngles.z = -0.055+0.092*sin(x*0.012-time*1.8)+0.042*sin(x*0.033-time*3.1)
        }
        for (i,n) in petals.enumerated(){
            let j=CGFloat(i)
            let cycle=time/(6.5+CGFloat(i%4))+j*0.618
            let u=cycle-cycle.rounded(.down)
            let start=(j*193+cycle.rounded(.down)*337).truncatingRemainder(dividingBy:area.width)
            let x=start+u*72+11*sin(time*1.8+j)
            let ground=pet.ground(at:frame.minX+start+36,area)-floor
            n.position=V(x,ground+8+121*(1-u)+4*sin(time*2+j),4)
            n.eulerAngles=V(time*1.9+j,0.6*sin(time+j),time*1.5+j)
            n.opacity=ease(u*6)*ease((1-u)*7)
        }
    }
}
