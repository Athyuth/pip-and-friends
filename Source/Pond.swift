import Cocoa
import SceneKit

// All ducks and water live in the existing click-through meadow scene.
final class Pond {
    let root=Node()
    let limit=5
    private let defaults=UserDefaults.standard
    private(set) var count=3
    private(set) var enabled=true
    private(set) var walking=false
    private var ducks=[Duckling]()
    private var previousTime:CGFloat?
    private var feeding:CGFloat=0
    private var built=false
    // Lead the line from the right on the way out and the left on the way home.
    private enum Trip {case pond, out, pause, back}
    private var trip=Trip.pond
    private var wait:CGFloat=4
    private var distance:CGFloat=0
    private var speed:CGFloat=0
    private var destination:CGFloat=0
    private var requested=false
    private var exploring:CGFloat=0
    private enum Game {case meet, scatter, follow}
    private weak var buddy:PetView?
    private var game=Game.meet
    private var elapsed:CGFloat=0
    private var turn:CGFloat=0
    private var cooldown:CGFloat=0
    private var lastBuddy:Int?
    private var hopTime:CGFloat=2

    private func releaseBuddy(){
        buddy?.duckGoal=nil
        buddy=nil
        hopTime=2
    }

    // Pet targets use screen coordinates. Duck targets use the pond's local space.
    private func play(_ friends:[PetView],_ frame:CGRect,_ dt:CGFloat)->CGFloat? {
        let scale=root.scale.x
        let origin=frame.minX+root.position.x
        let half=19*CGFloat(count-1)
        let front=origin+(distance+half)*scale
        func ready(_ p:PetView)->Bool {
            p.available && p.groupX==nil && p.playX==nil && !p.dozing && p.napTime==0 && p.wakeTime==0
        }
        if let p=buddy {
            if !friends.contains(where:{$0===p}) || !ready(p) || p.duckGoal==nil || elapsed>14 {
                releaseBuddy()
                return nil
            }
        } else {
            guard cooldown<=0, distance>135+half else {return nil}
            let nearby=friends.filter { p in
                let gap=p.panel.frame.midX-front
                return ready(p) && gap>p.bounds.width*0.3 && gap<210 &&
                    front+180+p.bounds.width<frame.maxX
            }
            let fresh=nearby.filter {$0.species != lastBuddy}
            guard let p=(fresh.isEmpty ? nearby:fresh).randomElement() else {return nil}
            buddy=p
            lastBuddy=p.species
            elapsed=0
            game = .meet
            p.duckGoal=p.panel.frame.midX
            cooldown=CGFloat.random(in:16...25)
        }
        guard let p=buddy else {return nil}
        elapsed+=dt
        let gap=p.bounds.width*0.36+16*scale
        let x=p.panel.frame.midX
        let behind=(x-gap-origin)/scale-half
        func lead(){
            game = .follow
            p.duckGoal=min(frame.maxX-p.bounds.width*0.55,x+CGFloat.random(in:310...520))
        }
        if game == .meet && x-front<gap+16 {
            if p.species==0 {
                lead()
            } else {
                game = .scatter
                turn=max(106+half,distance-145)
                hopTime=0
                if p.hop>=1.23 && p.jumpAge>0.8 {p.jumpAge=0;p.nextLeap=p.last+1.6}
            }
        }
        if game == .scatter {
            p.duckGoal=front+gap
            if distance>turn+2 || x-front>gap+24 {return turn}
            lead()
            hopTime=0
        }
        if game == .follow,let target=p.duckGoal,elapsed>10 || x>=target-4 {
            releaseBuddy()
            return nil
        }
        return max(106+half,behind)
    }

    var positions:[CGFloat] {ducks.map {root.position.x+$0.root.position.x*root.scale.x}}
    private var ripples=[Node]()
    var status:String {
        if !enabled {return "Hidden"}
        if feeding>0 {return "Nibbling peas"}
        if let p=buddy {return ["Following Pip","Kitten tag","Puppy tag"][p.species]}
        switch trip {
        case .pond:return "Swimming"
        case .out:return "Waddling"
        case .pause:return "Exploring"
        case .back:return "Returning to pond"
        }
    }

    init(){
        let hidden=defaults.object(forKey:"visiblePets") as? Int == 0 && defaults.bool(forKey:"birdsOff")
        enabled=defaults.object(forKey:"pondEnabled") as? Bool ?? !hidden
        count=max(1,min(limit,defaults.object(forKey:"duckCount") as? Int ?? 3))
        if defaults.bool(forKey:"ducksWalk") {walk(true)}
        root.isHidden = !enabled
    }

    func set(_ on:Bool){
        enabled=on
        defaults.set(on,forKey:"pondEnabled")
        root.isHidden = !on
        previousTime=nil
        if !on {feeding=0;releaseBuddy()}
        family.updateTimer()
    }
    func resize(_ n:Int){
        count=max(1,min(n,limit))
        defaults.set(count,forKey:"duckCount")
        if built {syncDucks()}
    }
    func walk(_ on:Bool){
        releaseBuddy()
        walking=on
        requested=on
        defaults.removeObject(forKey:"ducksWalk")
        destination=0
        speed=0
        trip=on ? .out:(distance>0 ? .back:.pond)
        wait=on ? 0:22
        feeding=0
    }
    func feed(){if enabled {releaseBuddy();feeding=5.4}}

    private func syncDucks(){
        while ducks.count>count {ducks.removeLast().root.removeFromParentNode()}
        while ducks.count<count {
            let d=Duckling()
            root.addChildNode(d.root)
            ducks.append(d)
        }
    }
    private func build(){
        built=true
        let bank=Node()
        // A low oval basin with a mossy lip, pebbles, reeds and water lilies.
        ball(bank,0,0,0,105,17,2,0x53904f)
        ball(bank,0,1,2,100,15,2,0xb2d477)
        ball(bank,0,2,4,96,13.5,1.5,0x2a9db0)
        ball(bank,0,0,5,91,10,1.4,0x57c9d5)
        for s:CGFloat in [-1,1] {
            for i in 0..<3 {
                let j=CGFloat(i)
                let base=s*(82+j*6)
                let angle=s*(0.2-j*0.26)
                let h:CGFloat=[17,24,14][i]
                ball(bank,base-sin(angle)*h/2,7+cos(angle)*h/2,4,0.85,h/2,0.8,0x457a39).eulerAngles.z=angle
                ball(bank,base-sin(angle)*h,7+cos(angle)*h,4,2,5,1.7,0xa96534).eulerAngles.z=angle
                ball(bank,s*(89+j*5),-4+j*2,7,6-j,4-j*0.6,3, i==1 ? 0xb29779:0xd9bf93)
            }
        }
        for x:CGFloat in [-68,57] {
            ball(bank,x,-6,7,10,3.1,1.1,0x398857)
            for i in -2...2 {
                let a=CGFloat(i)*0.55
                let petal=ball(bank,x+sin(a)*3,-5+cos(a)*2,9,1.9,3.7,1.1,i%2==0 ? 0xff96b5:0xffdeed)
                petal.eulerAngles.z = -a
            }
            ball(bank,x,-4,10,2,1.4,1,0xffcf49)
        }
        root.addChildNode(bank.flattenedClone())
        for i in 0..<5 {
            let r=ball(root,CGFloat(i-2)*32,-3-5*sin(CGFloat(i)*2.2),8,8,0.78,0.55,0xcbf9fb)
            ripples.append(r)
        }
        syncDucks()
    }

    func update(time:CGFloat,frame:CGRect,dock:CGRect,ground:CGFloat,padding:CGFloat,friends:[PetView]=[]){
        guard enabled else {return}
        if !built {build()}
        let dt=min(0.1,max(0,time-(previousTime ?? time)))
        previousTime=time
        // Anchor to the left edge. If the Dock starts inside the pond, use
        // its top edge for the entire basin instead of cutting through it.
        let bankWidth:CGFloat=226
        let edge=dock.isNull ? frame.width:dock.minX-frame.minX-padding
        let overDock = !dock.isNull && edge<bankWidth
        let available=overDock ? dock.maxX-frame.minX:min(frame.width,edge)
        let scale=min(1,max(0.35,available/bankWidth))
        let y=overDock ? dock.maxY-frame.minY:ground
        root.position=V(113*scale,y+17*scale,16)
        root.scale=V(scale,scale,scale)
        feeding=max(0,feeding-dt)
        for (i,r) in ripples.enumerated(){
            r.scale.x=5+4*sin(time*2.3+CGFloat(i)*1.6)
        }
        let end=max(0,(frame.width-18)/scale-113)
        let maxTravel=max(0,end-CGFloat(count-1)*19)
        let travelTime=feeding>0 ? CGFloat(0):dt
        wait=max(0,wait-travelTime)
        if trip == .pond && wait==0 && maxTravel>120 {
            trip = .out
            walking=true
        }
        if trip == .out && destination==0 {
            destination=maxTravel*(requested ? 0.96:CGFloat.random(in:0.70...0.94))
        }
        destination=min(destination,maxTravel)
        distance=min(distance,maxTravel)
        if trip == .pause && wait==0 {trip = .back}
        cooldown=max(0,cooldown-dt)
        hopTime+=dt
        let social=trip == .out && feeding==0 ? play(friends,frame,dt):nil
        let goal=min(maxTravel,social ?? (trip == .out ? destination:(trip == .back ? 0:distance)))
        let dx=goal-distance
        let pace:CGFloat=social != nil ? (game == .scatter ? 82:122):trip == .back ? 104:86
        let desired=dx.sign == .minus ? -min(pace,sqrt(320*abs(dx))):min(pace,sqrt(320*abs(dx)))
        speed+=max(-180*dt,min(180*dt,(feeding>0 ? 0:desired)-speed))
        distance+=max(-abs(dx),min(abs(dx),speed*dt))
        if abs(distance-goal)<0.25 {
            distance=goal
            speed=0
            if trip == .out && social==nil {
                trip = .pause
                wait=CGFloat.random(in:1.7...3.8)
            } else if trip == .back {
                trip = .pond
                walking=false
                destination=0
                wait=requested ? 22:CGFloat.random(in:9...19)
                requested=false
            }
        }
        exploring+=((trip == .pause ? 1:0)-exploring)*(1-exp(-dt*4))
        for (i,d) in ducks.enumerated(){
            let j=CGFloat(i)
            let slot=j-CGFloat(count-1)*0.5
            let swim=slot*min(45,143/CGFloat(count))+(count>3 ? 5:13)*sin(time*1.37+j*0.9)
            let drift=exploring*6*sin(time*2+j*1.2)
            let trail=distance+38*slot+3*sin(distance/33+j)+drift
            let x=min(end,max(-85,swim+(trail-swim)*ease(distance/105)))
            let shore=ease((x-72)/40)
            let water=4+3.1*sin(time*1.9+j*2.1)
            var land:CGFloat = -9
            if !dock.isNull {
                // Follow the same raised section of grass as the other pets.
                let worldX=frame.minX+root.position.x+scale*x
                let inside=min(worldX-dock.minX+padding,dock.maxX+padding-worldX)
                let blend=ease((inside+22)/44)
                let stepHeight=dock.maxY-frame.minY
                land+=(stepHeight*blend-y)/scale+sin(.pi*blend)*14
            }
            let jump=sin(.pi*min(1,max(0,(hopTime-0.065*(CGFloat(count-1)-j))/0.36)))
            d.update(x:x,y:jump*9+water+(land-water)*shore,time:time+0.57*j,dt:dt,walk:shore,food:feeding)
        }
    }
}

private final class Duckling {
    let root=Node(),body=Node(),neck=Node()
    private var feet=[Node]()
    private let pea=Node()
    private var initialized=false
    private var yaw:CGFloat=0
    private var cycle:CGFloat=0

    init(){
        root.addChildNode(body)
        body.addChildNode(neck)
        let torso=Node(),face=Node()
        ball(torso,0,1,0,8.1,6.8,10,0xffc638)
        ball(torso,0,0,4,7.3,5.3,7,0xffe792)
        ball(torso,0,4,-8,4,3.2,6,0xffcf44).eulerAngles.x=0.48
        ball(face,0,0,0,7.7,7.4,7.5,0xffdd54)
        ball(face,0,7,-1,1.9,3.1,1.6,0xffd444).eulerAngles.x = -0.82
        ball(face,0,-2,7.2,4.6,1.8,4,0xff8520)
        for side:CGFloat in [-1,1] {
            ball(torso,side*7,1,-1,2.1,4.3,6.5,0xffdf5c)
            ball(face,side*4.3,0.4,5.75,1.56,1.95,1.24,0x362530)
            ball(face,side*4.3-0.25,1.04,6.91,0.52,0.52,0.37,0xffffff)
            ball(face,side*5.3,-2,4.86,1.7,0.92,0.8,0xff9d67)
            feet.append(ball(root,side*3,-5,2,2.8,1.3,4.1,0xff8318))
        }
        body.addChildNode(torso.flattenedClone())
        neck.addChildNode(face.flattenedClone())
        root.addChildNode(pea)
        ball(pea,0,0,0,2.3,2.3,2.3,0x79cb39)
        pea.isHidden=true
    }

    func update(x:CGFloat,y:CGFloat,time:CGFloat,dt:CGFloat,walk:CGFloat,food:CGFloat){
        if !initialized {root.position=V(x,y,28);initialized=true}
        let delta=x-root.position.x
        let step=max(-dt*144,min(dt*144,delta))
        let height=root.position.y+max(-dt*410,min(dt*410,y-root.position.y))
        root.position=V(root.position.x+step,height,28)
        let heading=1.02*tanh(delta*1.6)+0.11*sin(time*2)
        yaw+=(heading-yaw)*(1-exp(-dt*6))
        root.eulerAngles.y=yaw
        cycle+=abs(step)*CGFloat.pi/14
        let gait=walk*ease(abs(step)/max(0.001,dt*35))
        let stride=sin(cycle)*gait
        let dip=food>0 ? ease(food/0.5)*ease((5.4-food)/0.45)*pow(max(0,sin(time*5)),2):0
        // Shift over the planted foot while the opposite web swings forward.
        body.position=V(1.55*stride,0.65*sin(time*3.5)*(1-gait)+1.35*stride*stride,0)
        body.eulerAngles.z = -0.19*stride
        body.eulerAngles.y=0.15*cos(cycle)*gait
        neck.eulerAngles.z=0.15*stride
        neck.eulerAngles.y = -body.eulerAngles.y
        neck.position=V(0,9.3-7*dip,4.5+2*dip-0.95*sin(2*cycle)*gait)
        neck.eulerAngles.x=0.09*sin(time*4)+0.87*dip
        for (i,f) in feet.enumerated(){
            f.isHidden=walk<0.2
            let phase=i==0 ? stride:-stride
            f.position.y = -5+max(0,phase)*3.1
            f.eulerAngles.x=0.44*max(0,phase)*cos(cycle)*(i==0 ? 1:-1)
            f.position.z=1-cos(cycle)*gait*(i==0 ? 6:-6)
        }
        pea.position=V(0,-1,15)
        pea.isHidden=food<=0 || dip>0.76
    }
}
