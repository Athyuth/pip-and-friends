import Cocoa
import SceneKit

final class Yawn {
    let pivot:Node
    init(_ head:Node,_ y:CGFloat,_ z:CGFloat,_ radius:CGFloat){
        pivot=joint(head,0,y,z)
        ball(pivot,0,-0.147,0,radius,0.194,0.058,0x522730)
        ball(pivot,0,-0.234,0.042,radius*0.72,0.075,0.024,0xef8984)
        pivot.isHidden=true
    }
    func open(_ amount:CGFloat){
        pivot.isHidden=amount<0.045
        pivot.scale=V(0.57+0.43*amount,max(0.01,amount),1)
    }
}

final class Companion {
    var reach:CGFloat=0,yawn:CGFloat=0
    lazy var mouth=Yawn(head,-0.47,cat ? 1.139:1.303,cat ? 0.141:0.171)
    let root=Node(),head=Node(),body=Node(),tail=Node(),snout=Node(),tongue=Node()
    let cat:Bool,food=Node(),serving=Node()
    var ears=[Node](),legs=[Node](),eyes=[Node](),lids=[Node]()
    var t:CGFloat=0,phase:CGFloat=0
    var limbs=[[Node]](), plume=[Node]()
    var strideBlend:CGFloat=0, wag:CGFloat=0
    // Overlapping weights keep the fur continuous across flexing joints.
    func skinWeights(_ mesh:SCNGeometry,_ count:Int,_ along:(Int,Float)->Float)->(SCNGeometrySource,SCNGeometrySource) {
        let points=mesh.sources(for:.vertex)[0]

        var ids=[UInt16](), weights=[Float]()
        points.data.withUnsafeBytes { raw in
            for i in 0..<points.vectorCount {
                let y=raw.loadUnaligned(fromByteOffset:points.dataOffset+i*points.dataStride+4,as:Float.self)
                let f=min(Float(count-1),max(0,along(i,y)))
                let a=min(Int(f),count-2)
                let u=f-Float(a)
                ids += [UInt16(a),UInt16(a+1)]
                weights += [1-u,u]
            }
        }
        let w=SCNGeometrySource(data:weights.withUnsafeBytes{Data($0)},semantic:.boneWeights,vectorCount:points.vectorCount,usesFloatComponents:true,componentsPerVector:2,bytesPerComponent:4,dataOffset:0,dataStride:8)
        let id=SCNGeometrySource(data:ids.withUnsafeBytes{Data($0)},semantic:.boneIndices,vectorCount:points.vectorCount,usesFloatComponents:false,componentsPerVector:2,bytesPerComponent:2,dataOffset:0,dataStride:4)
        return (w,id)
    }
    func skin(_ mesh:SCNGeometry,_ parent:Node,_ count:Int,_ sources:(SCNGeometrySource,SCNGeometrySource))->[Node] {
        let bones=(0..<count).map{_ in joint(parent,0,0,0)}
        let node=Node(geometry:mesh)
        parent.addChildNode(node)
        let bind=bones.map{_ in NSValue(scnMatrix4:SCNMatrix4Identity)}
        node.skinner=SCNSkinner(baseGeometry:mesh,bones:bones,boneInverseBindTransforms:bind,boneWeights:sources.0,boneIndices:sources.1)
        return bones
    }
    func swingTail(_ cycle:CGFloat,_ run:CGFloat,_ fast:CGFloat,_ low:CGFloat){
        let amplitude:CGFloat=cat ? 0.18+0.12*run:0.29+0.28*run
        var y:CGFloat=0,z:CGFloat=0,x:CGFloat=0
        var previous=V()
        for (i,bone) in plume.enumerated(){
            let u=CGFloat(i)/CGFloat(plume.count-1)
            let wave=sin(wag-u*(cat ? 2.4:1.63))
            let sweep=amplitude*wave+run*0.104*sin(cycle-1.36*u)
            let curl:CGFloat=cat ? 0.46*u*u*sin(wag*0.68-u)-0.17*fast:0.102*sin(2*wag-2*u)-0.18*fast
            let pitch=(curl+0.069*run*sin(2*cycle-u))*(1-low)
            let roll=sweep*(1-low)
            let point=V(0,1.44*u,-0.57*sin(u*2.57))
            let rotation=SCNMatrix4MakeRotation(pitch,1,0,0)
            bone.transform=rotation
            bone.eulerAngles.z=roll
            // Integrate each rotated segment so the tip follows the base at constant length.
            let dy=point.y-previous.y,dz=point.z-previous.z
            let v=dy*cos(pitch)-dz*sin(pitch)
            x-=v*sin(roll);y+=v*cos(roll);z+=dy*sin(pitch)+dz*cos(pitch)
            let py=point.y*cos(pitch)-point.z*sin(pitch)
            bone.position=V(x+py*sin(roll),y-py*cos(roll),z-point.y*sin(pitch)-point.z*cos(pitch))
            previous=point
        }
    }
    var playBow:CGFloat=0,ballFocus:CGFloat=0
    var leap:CGFloat=0
    var pillow:CGFloat=0
    var nose:V {snout.convertPosition(V(),to:nil)}
    static func sculpt(_ name:String)throws->SCNGeometry {
        let path=Bundle.main.resourceURL!.appendingPathComponent("Pets/"+name+".mesh")
        let bytes=try Data(contentsOf:path,options:.mappedIfSafe)
        guard let (n,_)=meshCounts(bytes,stride:40) else {throw CocoaError(.fileReadCorruptFile)}
        func attr(_ key:SCNGeometrySource.Semantic,_ off:Int,_ size:Int)->SCNGeometrySource {
            SCNGeometrySource(data:bytes,semantic:key,vectorCount:n,usesFloatComponents:true,componentsPerVector:size,bytesPerComponent:4,dataOffset:8+off,dataStride:40)
        }
        let faces=bytes.subdata(in:8+n*40..<bytes.count)
        let el=SCNGeometryElement(data:faces,primitiveType:.triangles,primitiveCount:faces.count/12,bytesPerIndex:4)
        let g=SCNGeometry(sources:[attr(.vertex,0,3),attr(.normal,12,3),attr(.color,24,4)],elements:[el])
        let m=SCNMaterial()
        m.lightingModel = .blinn
        m.diffuse.contents=NSColor.white
        m.specular.contents=NSColor(white:0.038,alpha:1)
        g.materials=[m]
        return g
    }
    init(_ name:String)throws{
        cat=name=="Cat"

        root.addChildNode(head);root.addChildNode(body);body.addChildNode(tail)
        head.geometry=try Self.sculpt(name+"Head")
        body.geometry=try Self.sculpt(name+"Body")
        let leg=try Self.sculpt(name+"Leg")
        let legWeights=skinWeights(leg,3){ _,y in
            y > -0.39 ? -y/0.39 : 1+(-y-0.39)/0.32
        }
        let ink=0x382328
        let kitten=cat
        let depth:CGFloat=cat ? 1.143:1.305
        let fur=cat ? 0x796861:0xba6c2d
        for s:CGFloat in [-1,1] {
            for z:CGFloat in [-0.76,0.44] {
                let limb=joint(root,s*0.391,1,z)
                limbs.append(skin(leg,limb,3,legWeights))
                legs.append(limb)
            }
            let ear=joint(head,s*(cat ? 0.641:0.899),cat ? 0.59:0.53,-0.036)
            ears.append(ear)
            if cat {
                for inner in [false,true] {
                    let layer=joint(ear,0,inner ? 0.046:0,inner ? 0.203:0)
                    layer.geometry=surface(32,40,inner ? 0xe2a394:fur){i,a in
                        let u=Float(i)/32
                        let r=pow(1-u,0.65)*min(1,0.61+u*4)
                        let width:Float=inner ? 0.301:0.418
                        let rise:Float=inner ? 0.716:0.914
                        let thick:Float=inner ? 0.117:0.352
                        return P3(width*r*cos(a),rise*u,thick*r*sin(a)-0.13*u)
                    }
                }
                for i in 0...2 {
                    let spike=ball(ear,CGFloat(i-1)*0.041,0.879,-0.111,0.028,0.178,0.036,0x524549)
                    spike.eulerAngles.z=CGFloat(i-1)*0.29
                }
                for i in 0...2 {
                    let whisker=ball(head,s*0.792,-0.39-CGFloat(i)*0.078,0.799,0.411,0.008,0.009,0x65504c)
                    whisker.eulerAngles.z=s*CGFloat(1-i)*0.19
                    whisker.eulerAngles.y=s*0.22
                }
            } else {
                ear.geometry=surface(44,48,fur){i,a in
                    let u=Float(i)/44
                    let r=pow(max(0,sin(.pi*u)),0.54)
                    let width:Float=0.329+0.095*u
                    return P3(width*r*cos(a),0.16-1.46*u,0.33*r*sin(a)+0.32*u*u)
                }
            }
            let eye=joint(head,s*0.49,-0.091,0.805)
            eye.eulerAngles.y=s*0.38
            eyes.append(eye)
            ball(eye,0,0,0,0.203,0.249,0.109,ink)
            ball(eye,0,-0.02,0.044,0.17,0.205,0.087,cat ? 0x446f68:0x844929)
            ball(eye,0,0.006,0.079,0.134,0.176,0.074,0x241820)
            ball(eye,-0.057,0.091,0.148,0.053,0.059,0.024,0xffffff)
            ball(eye,0.063,-0.069,0.145,0.021,0.021,0.011,0xfff4ec)
            let lid=joint(head,s*0.49,-0.106,0.829)
            lid.eulerAngles.y=s*0.39
            lid.geometry=surface(24,10,ink){i,a in
                let u=Float(i)/12-1
                return P3(u*0.216,0.078*u*u+0.022*cos(a),0.024*sin(a))
            }
            lids.append(lid)
            let brow=ball(head,s*0.504,0.285,0.801,0.137,0.045,0.043,fur)
            brow.eulerAngles.z = -0.23*s
            brow.eulerAngles.y=s*0.45
            let lip=joint(head,s*0.13,-0.489,depth-0.026)
            lip.geometry=surface(20,8,ink){i,a in
                let u=Float(i)/10-1
                return P3(u*0.13,0.055*u*u+0.015*cos(a),0.016*sin(a))
            }
        }
        head.addChildNode(snout)
        snout.position=V(0,-0.301,depth-0.005)
        ball(snout,0,0,0,cat ? 0.116:0.176,cat ? 0.077:0.124,0.097,cat ? 0xad5e5a:ink)
        ball(snout,-0.031,0.048,0.078,0.041,0.016,0.012,0xf9d5be)
        makeDish()
        head.addChildNode(tongue)
        tongue.position=V(0,-0.503,depth-0.071)
        ball(tongue,0,-0.08,0,0.106,0.157,0.066,0xeb7d82)
        tail.position=V(0,0.12,-0.816)
        let brush=surface(54,32,fur){i,a in
            let u=Float(i)/54
            let r:Float=(kitten ? 0.268:0.176)*pow(max(0,sin(.pi*u)),0.49)
            return P3(r*cos(a),1.44*u,-0.57*sin(u*2.57)+r*sin(a))
        }
        plume=skin(brush,tail,10,skinWeights(brush,10){i,_ in Float(i/32)/6})
        let collar=SCNTorus(ringRadius:0.56,pipeRadius:0.083)
        collar.firstMaterial?.diffuse.contents=color(cat ? 0x27a999:0xd54e47)
        let band=joint(body,0,0.558,0.492)
        band.geometry=collar
        ball(band,0,-0.112,0.603,0.118,0.132,0.051,0xffbf46)
    }
    func makeDish(){
        root.addChildNode(food)
        food.isHidden=true
        food.position=V(0,0.069,1.48)
        let glaze=cat ? 0x2db3b5:0xe15845
        let profile:[(Float,Float)]=[(0.01,0),(0.58,0),(0.67,0.04),(0.72,0.14),(0.76,0.42),(0.73,0.48),(0.66,0.47),(0.61,0.22),(0.51,0.12),(0.01,0.12)]
        food.geometry=surface(profile.count-1,64,glaze){i,a in
            let (r,h)=profile[i]
            return P3(r*cos(a),h,r*sin(a))
        }
        let rim=joint(food,0,0.465,0)
        rim.geometry=SCNTorus(ringRadius:0.713,pipeRadius:0.047)
        rim.geometry?.firstMaterial?.diffuse.contents=color(0xfff2d7)
        let emblem=joint(food,0,0.212,0.748)
        ball(emblem,0,-0.026,0,0.095,0.069,0.016,0xfff2d7)
        for i in -1...1 {
            ball(emblem,CGFloat(i)*0.09,0.09-0.036*CGFloat(abs(i)),0,0.036,0.044,0.021,0xfff2d7)
        }
        food.addChildNode(serving)
        if cat {
            let milk=SCNCylinder(radius:0.659,height:0.061)
            milk.firstMaterial?.diffuse.contents=color(0xfffdf5)
            serving.geometry=milk
        } else {
            for i in 0..<36 {
                let a=CGFloat(i)*2.39996
                let r=0.55*sqrt(CGFloat(i)/35)
                let tint=[0x8a4627,0xc8803b,0x663822,0xaf622d][i%4]
                let piece=ball(serving,r*cos(a),0.124-r*0.21,r*sin(a),0.112,0.093,0.109,tint)
                piece.eulerAngles.x=a
            }
        }
    }
    func pose(_ dt:CGFloat,_ yaw:CGFloat,_ speed:CGFloat,_ sit:CGFloat,_ sleep:CGFloat,_ meal:CGFloat,_ jump:CGFloat,_ gaze:V){
        t+=dt
        let run=ease(speed/0.24)*(1-sit)
        strideBlend+=(ease((speed-0.5)/0.79)-strideBlend)*(1-exp(-dt*9))
        let sprint=strideBlend
        let stride:CGFloat=cat ? 1.55+0.83*sprint:1.66+0.80*sprint
        phase+=dt*speed*4.4/(stride*0.87*sin(1.18))
        let cycle=2*CGFloat.pi*phase
        let bob=run*(cat ? 0.025+0.057*sprint:0.039+0.062*sprint)*(1-cos(2*cycle-0.5))
        wag+=dt*(cat ? 1.83+0.89*run:3.46+2.63*run)
        wag+=dt*ballFocus*(cat ? 0.7:4.6)
        let breath=sin(t*2.13)
        let low=ease(sleep/0.84)
        let chin=ease((sleep-0.19)/0.81)
        let dine=ease((Meal.duration-meal)/0.39)*ease(meal/0.42)
        let bite=ease((Meal.duration-0.24-meal)/0.62)*ease((meal-0.28)/0.52)
        let nibble=sin(meal*(cat ? 13:8.5))*bite
        let angle=yaw+0.39*dine+sleep*(cat ? -0.66:0.48)
        root.eulerAngles.y=angle
        root.scale=petScale
        root.position=V(-0.163*sin(angle),jump,0)
        body.position=V(0.037*run*sin(cycle),1.206-0.294*sit-0.249*low+bob+0.018*breath,-0.213)
        body.eulerAngles.x = -0.45*sit*(1-low)+0.053*run*sin(2*cycle-0.87)
        body.eulerAngles.y=0.073*run*sin(cycle)
        body.eulerAngles.z=0.047*run*sin(cycle-0.37)
        body.scale.y=1-0.202*low
        tail.eulerAngles.z=(cat ? 1.58:-1.4)*low
        tail.eulerAngles.x = -0.205-0.058*run*cos(cycle)
        swingTail(cycle,run,sprint,low)
        let faceY:CGFloat=cat ? 2.314:2.47
        let awake=faceY-0.282*sit+0.022*breath+bob*0.79
        head.position=V(0.042*run*sin(cycle-0.49),awake+(1.173-awake)*chin-0.41*bite+0.061*nibble,0.527-0.321*sit+0.375*low+0.28*bite)
        head.eulerAngles.x=gaze.x*(1-sleep)+0.041*low+bite*(cat ? 0.626:0.68)-0.058*nibble
        head.eulerAngles.y=gaze.y*(1-sleep)+(cat ? 0.31:-0.11)*chin
        head.eulerAngles.z=gaze.z*(1-sleep)+0.079*chin
        if pillow>0 && !cat {
            head.position.x-=0.39*pillow
            head.position.y+=(0.627+0.016*breath)*pillow
            head.position.z+=0.11*pillow
            head.eulerAngles.z+=0.23*pillow
            head.eulerAngles.y-=0.10*pillow
            body.position.x-=0.21*pillow
            body.eulerAngles.x-=0.23*pillow
        }
        body.position.y-=playBow*(cat ? 0.22:0.09)
        body.eulerAngles.x+=playBow*(cat ? 0.09:0.24)
        head.position.y-=playBow*(cat ? 0.32:0.4)
        head.position.z+=playBow*0.14
        head.eulerAngles.x+=0.17*ballFocus
        tail.eulerAngles.x+=playBow*0.26
        // Front paws slide forward while the hindquarters rise.
        body.eulerAngles.x+=reach*(cat ? 0.165:0.32)
        body.position.y+=reach*(cat ? 0.102:-0.085)
        body.scale.y+=reach*(cat ? 0.11:0.02)
        tail.eulerAngles.x+=0.21*reach
        head.position.y-=reach*(cat ? 0.19:0.44)
        head.position.z+=0.16*reach
        head.eulerAngles.x+=0.15*reach-0.225*yawn
        head.eulerAngles.z+=(cat ? 0.097:-0.078)*yawn
        mouth.open(yawn)
        let blink=max(yawn,ease(sleep/0.44),1-ease(abs(t.truncatingRemainder(dividingBy:cat ? 3.7:4.53)-2)/0.118))
        for eye in eyes {eye.scale.y=max(0.01,1-blink);eye.isHidden=blink>0.83}
        for lid in lids {lid.isHidden=blink<=0.83}
        tongue.isHidden=yawn>0.05 || cat || sleep>0.12 || meal>0
        tongue.scale.y=0.74+0.113*sin(t*6)+0.2*run
        for (i,ear) in ears.enumerated(){
            let s:CGFloat=i==0 ? -1:1
            let flap=run*sin(cycle*2-0.69)
            ear.eulerAngles.z=s*(cat ? -0.34-0.3*low-0.051*flap : 0.286+0.144*flap+0.124*low)
            ear.eulerAngles.x = -0.111*run*cos(cycle)
        }
        for (i,leg) in legs.enumerated(){
            let rear=i%2==0
            let s:CGFloat=i<2 ? -1:1
            // A four-beat walk shifts to diagonal pairs at a trot.
            let delay:CGFloat=cat ? 0.215+0.224*sprint:0.279+0.19*sprint
            let f=phase+(i<2 ? 0:0.5)-(rear ? 0:delay)
            let u=f-floor(f)
            let stance:CGFloat=(cat ? 0.641:0.614)-0.197*sprint
            let swing=max(0,(u-stance)/(1-stance))
            let step=(stance/2-u+ease(swing))*stride*run
            let arc=pow(sin(.pi*swing),2)*run
            let lift=arc*((cat ? 0.152:0.183)+0.121*sprint)
            let fold:CGFloat=rear ? 1.22*sit:1.16*low
            let hip:CGFloat=rear ? -0.767+0.223*sit:0.42
            let height:CGFloat=rear ? 1-0.81*(1-cos(fold)) : 0.273+0.727*cos(fold)
            let extend:CGFloat=rear ? -0.28*low:0.188*low
            let spread:CGFloat=rear ? 0.196*sit:0.081*low
            let bow:CGFloat=rear ? 0:reach*(cat ? 0.53:0.73)+playBow*(cat ? 0.36:0.58)
            leg.scale.z=1-0.36*low
            leg.eulerAngles=V(-fold-bow,rear ? s*0.47*sit:0,0)
            leg.position=V(s*(0.382+spread),height+0.84*(cos(bow)-1),hip+extend-0.19*bow)
            leg.eulerAngles.z+=s*leap*(rear ? 0.29:0.52)
            leg.eulerAngles.x+=leap*(rear ? 0.37:-0.43)
            leg.position.y+=0.1*leap
            let rig=limbs[i]
            let flex=(rear ? 1.0 : -1.0)*(0.056*run+arc*0.156)
            let shift=0.22*step
            // Keep the front and hind tracks apart when a paw swings through.
            let track:CGFloat=(rear ? -1:1)*run*(0.066+0.112*sprint)
            let outside:CGFloat=rear ? s*0.106*arc : 0
            rig[0].position=V(0,0.68*bob,shift)
            rig[1].position=V(outside*0.57,0.48*lift+0.37*bob,0.56*step+flex+track*0.57)
            // The wrist flexes during recovery, leaving a flat, stationary paw in stance.
            let toe=arc*(0.29+0.12*sprint)*cos(.pi*swing)
            rig[2].eulerAngles.x=toe
            rig[2].position=V(outside,lift+0.824*(cos(toe)-1),step+track+0.824*sin(toe))
        }
        food.isHidden=dine<0.01
        food.scale=V(dine,dine,dine)
        serving.position.y=0.456-0.136*ease((Meal.duration-0.43-meal)/(Meal.duration-0.95))
        if cat && bite>0.54 {
            tongue.isHidden=false
            tongue.scale.y=0.83-0.48*nibble
        }
    }
}

// The visible front wrist leads. Keep the shoulder attached and bend the elbow
// halfway toward the new paw position, blending back to the current gait.
extension Companion {
    func bat(_ side:CGFloat,_ weight:CGFloat,_ lift:CGFloat,_ follow:CGFloat){
        let i=side>0 ? 1:3
        let rig=limbs[i]
        let stride:CGFloat=(cat ? 0.79:0.88)+0.19*follow-0.27*lift
        let rise:CGFloat=(cat ? 0.31:0.19)+(cat ? 0.41:0.24)*lift+0.09*follow
        let roll:CGFloat=(cat ? -0.41:-0.2)*lift+0.15*follow
        for k in 0...2 {
            let node=rig[k]
            let f=CGFloat(k)*0.5
            let a=node.position
            let z=stride*f+(k==1 ? -0.13:0)+(k==2 ? 0.824*sin(roll):0)
            let y=rise*f+(k==1 ? 0.10:0)+(k==2 ? 0.824*(cos(roll)-1):0)
            node.position=V(a.x+(side*f*0.21-a.x)*weight,a.y+(y-a.y)*weight,a.z+(z-a.z)*weight)
        }
        rig[2].eulerAngles.x+=(roll-rig[2].eulerAngles.x)*weight
        head.eulerAngles.x+=0.13*weight
        body.eulerAngles.z+=side*0.064*weight
    }
}
