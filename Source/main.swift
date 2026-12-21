import Cocoa
import SceneKit

typealias Node = SCNNode
typealias V = SCNVector3
// Keep the walking scale through every turn. Panel width controls pet size.
let petScale=V(0.87,0.87,0.87)
let blue = 0xafbdc5, light = 0xc2cfd5, pink = 0xffabae, dark = 0x221932
func color(_ c:Int)->NSColor {
    NSColor(srgbRed:CGFloat(c>>16)/255, green:CGFloat((c>>8)&255)/255, blue:CGFloat(c&255)/255, alpha:1)
}
@discardableResult func joint(_ p:Node,_ x:CGFloat,_ y:CGFloat,_ z:CGFloat)->Node {
    let n=Node()
    p.addChildNode(n)
    n.position=V(x,y,z)
    return n
}
@discardableResult func ball(_ p:Node,_ x:CGFloat,_ y:CGFloat,_ z:CGFloat,_ a:CGFloat,_ b:CGFloat,_ d:CGFloat,_ c:Int)->Node {
    let n=joint(p,x,y,z)
    let g=SCNSphere(radius:1)
    // Tiny details (pupils, toes, kibble) occupy only a few pixels.
    g.segmentCount = max(a,b,d)<0.16 ? 12:24
    let m=SCNMaterial()
    m.diffuse.contents=color(c)
    m.lightingModel = .blinn
    m.specular.contents=NSColor(white:c == dark ? 0.65 : 0.085,alpha:1)
    m.shininess=0.34
    g.materials=[m]
    n.geometry=g
    n.scale=V(a,b,d)
    return n
}

func ease(_ value:CGFloat)->CGFloat {
    let u=min(1,max(0,value))
    return u*u*(3-2*u)
}
func strideLength(_ sprint:CGFloat)->CGFloat { 1.68+0.92*sprint }

// Closed rings with shared vertices and area-weighted normals.
typealias P3 = SIMD3<Float>
func surface(_ rows:Int,_ count:Int,_ tint:Int,_ sample:(Int,Float)->P3)->SCNGeometry {
    var points=[P3](), indices=[Int32]()
    for i in 0...rows {
        for j in 0..<count {
            points.append(sample(i,2 * Float.pi * Float(j)/Float(count)))
            if i==rows { continue }
            let a=Int32(i*count+j), b=Int32(i*count+(j+1)%count), d=Int32(count)
            indices += [a,b,a+d,b,b+d,a+d]
        }
    }
    var normals=[P3](repeating:.zero,count:points.count)
    for k in stride(from:0,to:indices.count,by:3) {
        let a=Int(indices[k]), b=Int(indices[k+1]), c=Int(indices[k+2])
        let n=simd_cross(points[b]-points[a],points[c]-points[a])
        normals[a]+=n; normals[b]+=n; normals[c]+=n
    }
    let verts=points.map{V($0.x,$0.y,$0.z)}
    let norms=normals.map{n -> V in
        let u=n/max(0.0000001,simd_length(n))
        return V(u.x,u.y,u.z)
    }
    var sources=[SCNGeometrySource(vertices:verts),SCNGeometrySource(normals:norms)]
    if tint==0xb0bdca || tint==light || tint==blue {
        var colors=[Float]()
        for i in 0...rows {
            let blend=min(1,max(0,(Float(i)/Float(rows)-0.28)*7))
            for j in 0..<count {
                let p=points[i*count+j]
                if tint==0xb0bdca {
                    let fold=0.9+0.10*sin(p.x*14+p.y*4)*max(0,-p.y)
                    let gray=0.54*fold+0.43*blend+0.16*max(0,-p.y)
                    colors += [gray,gray,gray,1]
                } else {
                    let dx=abs(p.x)-0.63, dy=p.y+0.315
                    let cheek:Float=tint==light && p.z>0.4 ? exp(-dx*dx/0.048-dy*dy/0.021) : 0
                    let shade:Float=tint==blue ? 0.88-0.085*p.y : 0.96+0.04*p.y
                    colors += [shade+cheek*0.29,shade-cheek*0.14,shade-cheek*0.18,1]
                }
            }
        }
        sources.append(SCNGeometrySource(data:colors.withUnsafeBytes{Data($0)},semantic:.color,vectorCount:verts.count,usesFloatComponents:true,componentsPerVector:4,bytesPerComponent:4,dataOffset:0,dataStride:16))
    }
    let g=SCNGeometry(sources:sources,elements:[SCNGeometryElement(indices:indices,primitiveType:.triangles)])
    let m=SCNMaterial()
    m.lightingModel = .blinn
    m.diffuse.contents=color(tint==0xb0bdca ? 0xc7d4da : tint)
    m.specular.contents=NSColor(white:0.045,alpha:1)
    m.isDoubleSided=true
    g.materials=[m]
    return g
}
// Each mesh starts with little-endian vertex and triangle counts.
func meshCounts(_ data:Data,stride:Int)->(Int,Int)? {
    guard data.count>=8 else {return nil}
    let vertices=Int(data.withUnsafeBytes{$0.loadUnaligned(as:UInt32.self)})
    let faces=Int(data.withUnsafeBytes{$0.loadUnaligned(fromByteOffset:4,as:UInt32.self)})
    guard vertices>0,faces>0,data.count==8+vertices*stride+faces*12 else {return nil}
    return (vertices,faces)
}

final class Elephant {
    let scene=SCNScene(), root=Node(), head=Node(), camera=Node()
    var legs=[Node](), ears=[Node](), eyes=[Node](), trunk=[Node]()
    var body=Node(), tail=Node()
    let cane=Node(), shadow=Node(), heart=Node()
    init(includeModel:Bool=true){
        let world=scene.rootNode
        world.addChildNode(root)
        world.addChildNode(camera)
        camera.camera=SCNCamera()
        camera.camera!.usesOrthographicProjection=true
        camera.camera!.orthographicScale=2.1
        camera.camera!.zNear=7
        camera.camera!.zFar=21
        camera.position=V(0,3.8,14)
        camera.look(at:V(0,1.95,0))
        func lamp(_ type:SCNLight.LightType,_ power:CGFloat,_ pos:V,_ tint:Int){
            let n=Node()
            n.light=SCNLight()
            n.light!.type=type
            n.light!.intensity=power
            n.light!.color=color(tint)
            world.addChildNode(n)
            n.position=pos
            if type != .ambient { n.look(at:V(0,0,0)) }
        }
        lamp(.ambient,350,V(),0xf0efff)
        lamp(.directional,1050,V(5,6,4),0xffefda)
        lamp(.directional,470,V(-5,2,3),0xc6defa)
        lamp(.directional,900,V(2,4,-5),0xffdfc6)
        world.addChildNode(shadow)
        for i in 1...6 {
            let r=CGFloat(i)*0.09
            ball(shadow,0,0,0,0.66+r,0.016,0.68+r,0x161737).opacity=0.045
        }
        world.addChildNode(heart)
        for s:CGFloat in [-1,1] {
            ball(heart,s*0.079,0,0,0.138,0.228,0.105,0xff315d).eulerAngles.z = -s*0.68
        }
        // Companions use the same camera, shadow, heart and gaze controls.
        // They have their own skinned geometry and need no elephant bones.
        guard includeModel else {
            trunk=[Node()]
            return
        }
        makeBaby()
        tail=joint(body,0,0.12,-1.03)
        tail.geometry=surface(26,16,0xd5bca4){i,a in
            let u=Float(i)/26
            let r:Float=0.039+0.058*exp(-u*9)
            return P3(r*cos(a),-0.79*u,-0.19*sin(u*2.6)-0.09*u+r*sin(a))
        }
        ball(tail,0,-0.80,-0.18,0.066,0.123,0.061,0x95674c)
        for foot in joints[13...16] {
            for j:CGFloat in [-1,0,1] {
                ball(foot,j*0.153,-0.177,0.367-j*j*0.036,0.082,0.094,0.047,0xf3ddc3)
            }
        }
        snout.addChildNode(cane)
        cane.position=V(0,0.12,0.095)
        cane.isHidden=true
        for j in 0..<4 {
            let x=CGFloat(j)*0.381-0.57
            let stalk=SCNCylinder(radius:0.099,height:0.38)
            stalk.firstMaterial?.diffuse.contents=color(j%2==0 ? 0x9bc445:0xb0d14a)
            let part=joint(cane,x,0,0)
            part.geometry=stalk
            part.eulerAngles.z = .pi/2
            ball(cane,x-0.18,0,0,0.034,0.114,0.114,0x638334)
            ball(cane,x-0.14,0,0,0.017,0.104,0.104,0xe8e985)
        }
        ball(cane,0.763,0,0,0.014,0.094,0.094,0xffedac)
        for i in 0...2 {
            let leaf=ball(cane,-0.82,0.09+CGFloat(i)*0.056,0,0.322,0.061,0.041,i==1 ? 0x34782e:0x68ac33)
            leaf.eulerAngles.z = -0.23-CGFloat(i)*0.42
        }
        makeCrown()
    }
    let babyMaterial=SCNMaterial()
    var joints=[Node]()
    let snout=Node()
    func makeBaby(){
        guard let url=Bundle.main.url(forResource:"Baby",withExtension:"mesh"),
              let bytes=try? Data(contentsOf:url,options:.mappedIfSafe),
              let (count,faces)=meshCounts(bytes,stride:64) else {
            let alert=NSAlert()
            alert.messageText="Pip couldn’t load the elephant model."
            alert.informativeText="Baby.mesh is missing or incomplete. Rebuild or reinstall Pip."
            alert.runModal()
            exit(EXIT_FAILURE)
        }
        func source(_ key:SCNGeometrySource.Semantic,_ offset:Int,_ size:Int)->SCNGeometrySource{
            SCNGeometrySource(data:bytes,semantic:key,vectorCount:count,usesFloatComponents:true,componentsPerVector:size,bytesPerComponent:4,dataOffset:8+offset,dataStride:56)
        }
        let indexBytes=bytes.subdata(in:(8+64*count)..<bytes.count)
        let geometry=SCNGeometry(sources:[source(.vertex,0,3),source(.normal,12,3),source(.color,24,4)],elements:[SCNGeometryElement(data:indexBytes,primitiveType:.triangles,primitiveCount:faces,bytesPerIndex:4)])
        let mat=babyMaterial
        mat.diffuse.contents=color(0xecdbcb)
        mat.specular.contents=NSColor(white:0.05,alpha:1)
        mat.lightingModel = .blinn
        geometry.materials=[mat]
        let points:[V]=[V(0,1.27,-0.2),V(0,2.33,-0.35),V(-0.85,2.47,-0.46),V(0.85,2.47,-0.46),V(-0.44,1.10,-0.83),V(-0.44,1.10,0.47),V(0.44,1.10,-0.83),V(0.44,1.10,0.47),V(0,2.14,0.46),V(0,1.75,0.985),V(0,1.58,1.48),V(-0.45,2.53,0.25),V(0.45,2.53,0.25),V(-0.44,0.30,-0.83),V(-0.44,0.30,0.47),V(0.44,0.30,-0.83),V(0.44,0.30,0.47)]
        for (i,p) in points.enumerated(){
            let sub=[2,3,8,9,10,11,12].contains(i)
            let parent=sub ? head : root
            let origin=sub ? points[1] : V()
            let n=i==1 ? head : Node()
            parent.addChildNode(n)
            n.position=V(p.x-origin.x,p.y-origin.y,p.z-origin.z)
            joints.append(n)
        }
        body=joints[0]
        ears=Array(joints[2...3])
        legs=Array(joints[4...7])
        eyes=Array(joints[11...12])
        trunk=(0..<12).map{_ in Node()}
        joints[10].addChildNode(snout)
        snout.position=V(0,0.34,0.25)
        let bind=points.map{NSValue(scnMatrix4:SCNMatrix4MakeTranslation(-$0.x,-$0.y,-$0.z))}
        let ids=SCNGeometrySource(data:bytes.subdata(in:(8+56*count)..<(8+64*count)),semantic:.boneIndices,vectorCount:count,usesFloatComponents:false,componentsPerVector:4,bytesPerComponent:2,dataOffset:0,dataStride:8)
        let mesh=Node(geometry:geometry)
        root.addChildNode(mesh)
        // SceneKit skinning needs packed weights. Interleaved weights leave the
        // mesh in its bind pose even while the joints and toes move.
        var weights=Data(count:count*16)
        weights.withUnsafeMutableBytes { dst in
            bytes.withUnsafeBytes { src in
                for i in 0..<count {
                    dst.baseAddress!.advanced(by:i*16).copyMemory(
                        from:src.baseAddress!.advanced(by:48+i*56),byteCount:16)
                }
            }
        }
        let weight=SCNGeometrySource(data:weights,semantic:.boneWeights,vectorCount:count,usesFloatComponents:true,componentsPerVector:4,bytesPerComponent:4,dataOffset:0,dataStride:16)
        mesh.skinner=SCNSkinner(baseGeometry:geometry,bones:joints,boneInverseBindTransforms:bind,boneWeights:weight,boneIndices:ids)

    }
    var footTargets=[V](repeating:V(),count:4)
    var footAngles=[CGFloat](repeating:0,count:4)
    var pivotDirection:CGFloat=0
    var planted:CGFloat=0
    func bendNose(){
        guard !joints.isEmpty else {return}
        // Foot targets stay level through stance. Blend into the hip rotation for folds and kicks.
        for (i,leg) in legs.enumerated(){
            let foot=joints[13+i]
            let point=leg.convertPosition(V(0,-0.8,0),to:root)
            let target=footTargets[i]
            let lock=planted*max(0,1-abs(leg.eulerAngles.x-footAngles[i])*4)
            foot.position=V(point.x+(target.x-point.x)*lock,point.y+(target.y-point.y)*lock,point.z+(target.z-point.z)*lock)
            foot.eulerAngles=V(leg.eulerAngles.x*(1-lock),leg.eulerAngles.y,leg.eulerAngles.z)
        }
        let lift=trunk[0].eulerAngles.x+0.265
        let turn=trunk[0].eulerAngles.z+trunk[6].eulerAngles.z*0.32
        for i in 8...10 {
            let u=CGFloat(i-8)/2
            joints[i].eulerAngles=V(lift*(0.22+0.24*u),turn*0.47,turn*0.28)
            joints[i].position.x=turn*u*0.64
            joints[i].position.y=[-0.19,-0.58,-0.75][i-8]-lift*u*0.43
            joints[i].position.z=[0.81,1.335,1.83][i-8]+lift*u*0.18
        }
    }
    // The skinner stores all three controls relative to the head. Rebuild
    // the chain from rotated rest segments so reaching never stretches it.
    func curlTrunk(_ weight:CGFloat=0,_ middle:CGFloat=0,_ end:CGFloat=0,_ tip:CGFloat=0){
        let rest=[V(0,-0.19,0.81),V(0,-0.39,0.525),V(0,-0.17,0.495)]
        let angles:[CGFloat]=[0,middle,end]
        var prior=V(),position=V()
        for i in 0..<3 {
            let bone=joints[8+i]
            let raw=bone.position
            let r=rest[i],angle=angles[i]
            let target=V(0,r.y*cos(angle)-r.z*sin(angle),r.z*cos(angle)+r.y*sin(angle))
            let segment=V(raw.x-prior.x,raw.y-prior.y,raw.z-prior.z)
            var delta=V(segment.x*(1-weight),segment.y*(1-weight)+target.y*weight,segment.z*(1-weight)+target.z*weight)
            let factor=hypot(r.y,r.z)/max(0.001,hypot(delta.x,hypot(delta.y,delta.z)))
            delta=V(delta.x*factor,delta.y*factor,delta.z*factor)
            position=V(position.x+delta.x,position.y+delta.y,position.z+delta.z)
            bone.position=position
            prior=raw
            if weight==0 {continue}
            let pitch=[middle*0.35,(middle+end)*0.5,tip][i]
            let rotation=simd_quatf(angle:Float(pitch),axis:SIMD3(1,0,0))
            bone.simdOrientation=simd_slerp(bone.simdOrientation,rotation,Float(weight))
        }
    }
    func sprayPose(_ age:CGFloat){
        let blend=ease(age/0.58)*(1-ease((age-3.65)/0.9))
        let lift=ease((age-0.76)/0.54)
        head.position.y-=0.32*blend*(1-lift)
        head.eulerAngles.x+=blend*(0.52-0.71*lift)
        curlTrunk(blend,0.38-0.32*lift,0.48-0.58*lift,1.26-1.54*lift+0.08*sin(age*6)*lift)
    }
    func sweepBall(_ side:CGFloat,_ weight:CGFloat,_ lift:CGFloat,_ follow:CGFloat){
        head.position.y-=0.17*weight
        head.eulerAngles.x+=(0.39-0.14*follow)*weight
        head.eulerAngles.y+=side*(0.13-0.27*lift+0.09*follow)*weight
        curlTrunk(weight,0.30+0.2*lift-0.17*follow,0.41+0.34*lift-0.22*follow,1.04+0.22*lift-0.36*follow)
    }
    func lieDown(_ amount:CGFloat,_ time:CGFloat){
        let settle=ease(amount)
        let nod=ease((amount-0.15)/0.85)
        let breath=sin(time*1.77)
        root.eulerAngles.y+=(-1.02-root.eulerAngles.y)*settle
        body.position.z-=0.18*settle
        body.position.y+=(0.82+0.023*breath-body.position.y)*settle
        body.scale.y+=(0.83+0.02*breath-body.scale.y)*settle
        head.position.z+=(0.89-head.position.z)*nod
        head.position.y+=(1.11+0.016*breath-head.position.y)*nod
        head.eulerAngles.x+=(0.24-head.eulerAngles.x)*nod
        head.eulerAngles.y+=(0.22-head.eulerAngles.y)*nod
        head.eulerAngles.z+=(0.10-head.eulerAngles.z)*nod
        for (i,leg) in legs.enumerated(){
            let rear=i%2==0
            let side:CGFloat=i<2 ? -1:1
            let fold:CGFloat=rear ? 1.19:-1.06
            leg.eulerAngles.x+=(fold-leg.eulerAngles.x)*settle
            leg.eulerAngles.y+=(side*(rear ? -0.35:0.18)-leg.eulerAngles.y)*settle
            leg.position.y+=(0.39-leg.position.y)*settle
            leg.position.y+=max(0,0.8*cos(leg.eulerAngles.x)-leg.position.y+0.20)
            if rear {leg.position.y-=0.18*settle}
            leg.position.x+=(side*(rear ? 0.46:0.60)-leg.position.x)*settle
            leg.position.z+=((rear ? -0.76:0.43)-leg.position.z)*settle
        }
        for (i,ear) in ears.enumerated(){
            ear.eulerAngles.z+=(i==0 ? -1:1)*0.25*nod
        }
    }
    func embrace(_ u:CGFloat,_ nest:Node){
        // Lean toward the kitten in scene space, even when Pip turns for the ducks.
        let lean=ease(u/0.82)
        let anchor=nest.position
        let chin=root.convertPosition(V(anchor.x+0.33,1.64,anchor.z-0.81),from:nil)
        let a=head.position
        head.position=V(a.x+(chin.x-a.x)*lean,a.y+(chin.y-a.y)*lean,a.z+(chin.z-a.z)*lean)
        let facing=simd_quatf(angle:-0.82,axis:SIMD3(0,1,0))*simd_quatf(angle:0.28,axis:SIMD3(1,0,0))
        head.simdOrientation=simd_slerp(head.simdOrientation,root.simdWorldOrientation.inverse*facing,Float(lean))
        let tuck=ease((u-0.18)/0.82)
        curlTrunk(tuck,0.06,0.48,0.96)
        let tip=joints[10]
        let turn=simd_quatf(angle:-1.7*Float(ease((u-0.44)/0.56)),axis:SIMD3(0,0,1))
        tip.simdOrientation=tip.simdOrientation*turn
    }
    lazy var mouth=Yawn(head,-0.356,0.975,0.17)
    func wakePose(_ reach:CGFloat,_ yawn:CGFloat){
        mouth.open(yawn)
        guard reach+yawn>0 else {return}
        head.eulerAngles.x-=0.125*yawn
        head.eulerAngles.z+=0.087*yawn
        head.position.y+=0.065*reach
        for (i,ear) in ears.enumerated(){ ear.eulerAngles.z+=(i==0 ? -1:1)*0.18*reach }
        for i in 8...10 {
            let f=CGFloat(i-7)/3
            joints[i].position.y+=f*(0.28*reach+0.55*yawn)
            joints[i].position.x-=f*f*0.54*yawn
            joints[i].eulerAngles.x-=f*(0.32*reach+0.46*yawn)
        }
    }
    let crown=Node()
    var gleams=[Node]()
    func makeCrown(){
        head.addChildNode(crown)
        crown.isHidden=true
        let gold=0xffb014
        let band=SCNTube(innerRadius:0.345,outerRadius:0.41,height:0.15)
        band.firstMaterial?.diffuse.contents=color(gold)
        joint(crown,0,0.072,0).geometry=band
        for y:CGFloat in [0.01,0.144] {
            let trim=SCNTorus(ringRadius:0.399,pipeRadius:0.025)
            trim.firstMaterial?.diffuse.contents=color(0xffda42)
            joint(crown,0,y,0).geometry=trim
        }
        let peaks=surface(4,120,gold){i,a in
            let u=Float(i)/4
            let tip=pow(0.5+0.5*cos(6*a),2)
            let r=0.404+0.082*u
            return P3(r*sin(a),0.13+u*(0.064+0.245*tip),r*cos(a))
        }
        joint(crown,0,0,0).geometry=peaks
        for i in 0..<6 {
            let a=CGFloat(i)*CGFloat.pi/3
            ball(crown,0.486*sin(a),0.432,0.486*cos(a),0.056,0.056,0.056,0xffdd56)
        }
        ball(crown,0,0.16,0.43,0.081,0.099,0.045,0xff3159)
        for _ in 0..<4 {
            let star=joint(scene.rootNode,0,0,2)
            star.isHidden=true
            for j in 0...1 {
                let ray=ball(star,0,0,0,0.03,0.15,0.02,0xffce27)
                ray.eulerAngles.z=CGFloat(j)*CGFloat.pi/2
                ray.geometry?.firstMaterial?.lightingModel = .constant
            }
            gleams.append(star)
        }
    }
    func victory(_ t:CGFloat,_ side:CGFloat){
        func beat(_ start:CGFloat,_ span:CGFloat)->CGFloat {
            let u=min(1,max(0,(t-start)/span))
            return pow(sin(.pi*u),2)
        }
        let first=beat(0.31,0.54), second=beat(0.76,0.54)
        let flourish=beat(1.21,0.55)
        let sway=side*(first-second+0.63*flourish)
        let pose=ease((t-1.35)/0.45)*(1-ease((t-2.36)/0.48))
        let cheer=ease((t-0.24)/0.48)*(1-ease((t-2.29)/0.50))
        let dip=beat(0.12,0.36)+0.68*beat(1.04,0.36)
        body.position.x += 0.13*sway
        body.position.y -= 0.08*dip
        head.position.x += 0.095*sway
        head.position.y += 0.055*abs(sway)-0.095*dip+0.065*pose
        head.eulerAngles.z += -0.095*sway+side*0.12*pose
        head.eulerAngles.x += 0.12*dip-0.11*pose
        for (i,leg) in legs.enumerated(){
            let left=i<2
            let lift=max(0,left ? sway : -sway)
            let front=i%2==1
            leg.position.y += (front ? 0.24 : 0.07)*lift
            leg.eulerAngles.x -= (front ? 0.62 : 0.14)*lift
            leg.eulerAngles.z = (left ? -1 : 1)*lift*0.18
        }
        for (i,ear) in ears.enumerated(){
            ear.eulerAngles.z += (i==0 ? -1 : 1)*cheer*(0.14+0.105*sin(13*t))
        }
        for (i,n) in trunk.enumerated(){
            let bent:CGFloat=i==0 ? -0.53 : -0.092
            let curl:CGFloat=i<5 ? 0.10 : 0.258
            n.eulerAngles.x += cheer*(bent-n.eulerAngles.x)
            n.eulerAngles.z += cheer*(side*curl+0.042*sway-n.eulerAngles.z)
        }
        let wink=beat(1.89,0.32)
        if !eyes.isEmpty {eyes[side>0 ? 0 : 1].scale.y *= 1-0.94*wink}
        let pop=ease((t-1.26)/0.22)*(1-ease((t-2.40)/0.32))
        crown.isHidden=pop<=0
        let size=pop*(1+0.09*beat(1.40,0.27))
        crown.scale=V(size,size,size)
        crown.position=V(-side*0.094,1.05+0.07*beat(1.27,0.38),-0.13)
        crown.eulerAngles.z=side*0.12
        for (i,n) in gleams.enumerated(){
            let u=CGFloat(i)
            let sparkle=beat(1.39+u*0.21,0.49)
            n.isHidden=sparkle==0
            let sign:CGFloat=i%2==0 ? -1 : 1
            n.position=V(sign*(0.83+u*0.09),3.54-0.089*u+0.10*sparkle,2)
            n.eulerAngles.z=0.45*sin(t*6+u)
            n.scale=V(sparkle,sparkle,sparkle)
        }
    }
    func pose(_ t:CGFloat,_ phase:CGFloat,_ run:CGFloat,_ yaw:CGFloat,_ love:CGFloat,_ held:Bool, sit:CGFloat=0, sleep:CGFloat=0, sprint:CGFloat=1, lids:CGFloat=0, stretch:CGFloat=0) {
        crown.isHidden=true
        for star in gleams {star.isHidden=true}
        let breath=sin(t*1.77)*sleep
        let settle=sin(.pi*sit)
        let droop=sin(.pi*sleep)
        let stand=1-sit
        body.eulerAngles.x = -0.17*sit*(1-sleep)
        body.position.z = -0.2-0.10*sit
        body.position.y=1.27-0.33*sit-0.32*sleep+0.04*breath
        body.scale.y=0.96-0.32*sleep+0.04*breath
        tail.eulerAngles.x=0.27+0.08*sin(t*2.7)+0.71*sit
        head.position.z=0.65-0.64*sit+0.11*sleep+0.10*settle
        let bounce=(0.5-0.5*cos(2*phase))*run
        let bob=(0.039+0.045*sprint)*bounce
        let sway=0.046*run*sin(phase-0.45)*(1-0.48*sprint)
        body.position.x=sway
        body.eulerAngles.z = -sway*0.63
        tail.eulerAngles.z=0.24*sin(phase-0.7)*run+0.08*sin(t*2)
        head.position.x=sway*0.64
        root.position.y=0.18*sleep+bob + 0.27*sin(.pi*love)
        shadow.opacity=held ? 0 : 1-root.position.y
        root.eulerAngles.y=yaw
        root.scale=petScale
        head.eulerAngles.y = -yaw*0.29
        head.eulerAngles.z=0.048*sin(t*2)*(1-sleep)+0.22*sleep+0.22*sin(love*6.28)
        head.eulerAngles.x=0.037*run*sin(2*phase-0.63)+0.11*sleep+0.13*settle+0.12*droop-0.16*stretch-0.19*sin(love*3.14)
        heart.opacity=min(1,love*4)
        heart.position=V(0.45,3.93-love*0.57,1)
        guard !joints.isEmpty else {trunk[0].eulerAngles=V();return}
        head.position.y=2.33+0.016*sin(t*3)*(1-run)-0.32*bob+0.15*stand-0.38*sleep+0.031*breath-0.06*settle+0.05*stretch
        for (i,n) in legs.enumerated(){
            let rear=i%2==0
            let side:CGFloat=i<2 ? -1 : 1
            // The hind foot leads the forefoot on each side by roughly a quarter cycle.
            let offset:CGFloat=(i<2 ? 0 : 0.5)+(rear ? 0 : -0.22-0.045*sprint)
            let cycle=phase/(2*CGFloat.pi)+offset
            let u=cycle-floor(cycle)
            let stance=0.65-0.14*sprint
            let swing=max(0,(u-stance)/(1-stance))
            // Linear ground contact, then a smooth return arc with matched end velocities.
            let reach=(stance/2-u+ease(swing))*strideLength(sprint)*run*(1-side*pivotDirection)
            let lift=pow(sin(.pi*swing),2)*(0.129+0.118*sprint)*run
            let angle=held ? (i==0 || i==3 ? 0.4 : -0.4) : -asin(reach*0.88)
            let fold:CGFloat=rear ? -1.26*ease(sit) : -0.18*sit-1.15*sleep
            n.eulerAngles=V(angle+fold,0,0)
            n.position.x=side*(0.44+(rear ? 0.20 : 0.005)*sit)
            let hip:CGFloat=rear ? -0.83+0.53*sit-0.36*sleep : 0.47
            n.position.z=hip+reach*0.14
            n.position.y=1.10+0.77*(cos(fold)-1)+lift*0.24-bob*0.33
            n.eulerAngles.y=rear ? side*0.31*sit : 0
            planted=held ? 0 : 1-ease(sit)
            footTargets[i]=V(side*0.44,0.30+lift-bob,hip+reach)
            footAngles[i]=angle+fold
        }
        for (i,n) in ears.enumerated(){
            n.eulerAngles.z=(i==0 ? 1 : -1)*(0.34*sleep-0.13*stretch+0.052*run*sin(2*phase-1.1))
            n.eulerAngles.y=(i==0 ? 1 : -1)*(0.01+0.089*sin(phase-0.8)*run+0.08*sin(t*3)*(1-run))
        }
        for n in eyes { n.scale.y=max(0.07,min(1-lids,abs(t.truncatingRemainder(dividingBy:3.9)-2)*12)) }
        let bendSide=2*ease((yaw+0.95)/0.95)-1
        let trumpet=ease((sin(t*0.83)-0.30)/0.70)*(1-sleep)*(1-run)
        for (i,n) in trunk.enumerated(){
            let wave=sin(t*2.1-CGFloat(i)*0.13)
            let base:CGFloat=i<6 ? -0.013 : -0.159
            n.eulerAngles.y = i==11 ? -0.27 : 0
            n.eulerAngles.x = i==0 ? -0.265-0.42*sleep+0.109*run*sin(phase-0.82)-0.31*trumpet-0.16*stretch : base-0.016*wave-0.078*trumpet-0.06*love
            n.eulerAngles.z=0.013*wave+bendSide*(i<5 ? 0.004 : (i<8 ? 0.186 : 0.429))+0.025*sleep+0.148*run*sin(phase-CGFloat(i)*0.105)
        }

    }
}

// Build a stitched match ball from the twelve vertices and twenty faces of an icosahedron.
enum Meal {
    static let duration:CGFloat=4.5
}

enum Soccer {
    static let ball:CGFloat=32
    static let goal=NSSize(width:300,height:210)
    static let netInset:CGFloat=42
}
// The ball is rigid. Share its stitched geometry between games and views.
private let soccerModel:Node = {
    let model=Node()
    matchBall(model)
    return model.flattenedClone()
}()
func matchBall(_ parent:Node){
    var pts=[P3]()
    let g:Float=(1+sqrt(5))/2
    for x:Float in [-1,1] {
        for y:Float in [-g,g] { pts += [P3(0,x,y),P3(x,y,0),P3(y,0,x)] }
    }
    ball(parent,0,0,0,0.989,0.989,0.989,0x344063)
    func patch(_ corners:[P3],_ tint:Int){
        let middle=corners.reduce(P3.zero,+)/Float(corners.count)
        var verts=[V](), normals=[V](), tris=[Int32]()
        for j in corners.indices {
            let a=corners[j], b=corners[(j+1)%corners.count]
            let base=Int32(verts.count)
            for row in 0...5 {
                let u=Float(row)*0.19
                for col in 0...6 {
                    let v=Float(col)/6
                    let point=simd_normalize(middle*(1-u)+(a*(1-v)+b*v)*u)
                    let q=point*(1.016-0.016*pow(u,5))
                    verts.append(V(q.x,q.y,q.z))
                    normals.append(V(point.x,point.y,point.z))
                    if row<5 && col<6 {
                        let k=base+Int32(row*7+col)
                        tris += [k,k+7,k+1,k+1,k+7,k+8]
                    }
                }
            }
        }
        let geo=SCNGeometry(sources:[SCNGeometrySource(vertices:verts),SCNGeometrySource(normals:normals)],elements:[SCNGeometryElement(indices:tris,primitiveType:.triangles)])
        let mat=SCNMaterial()
        mat.diffuse.contents=color(tint)
        mat.specular.contents=NSColor(white:0.28,alpha:1)
        mat.shininess=0.4
        mat.isDoubleSided=true
        geo.materials=[mat]
        parent.addChildNode(Node(geometry:geo))
    }
    func cut(_ a:P3,_ b:P3)->P3 { (a*2+b)/3 }
    for (i,a) in pts.enumerated(){
        let near=pts.indices.filter{abs(simd_distance(a,pts[$0])-2)<0.001}
        let axis=simd_normalize(a), x=simd_normalize(simd_cross(axis,pts[near[0]])), y=simd_cross(axis,x)
        func angle(_ k:Int)->Float {atan2(simd_dot(pts[k],y),simd_dot(pts[k],x))}
        let ring=near.sorted{angle($0)<angle($1)}
        patch(ring.map{cut(a,pts[$0])},0x101d42)
        for j in ring.indices {
            let k=ring[j], l=ring[(j+1)%5]
            if i<k && i<l {
                let b=pts[k], c=pts[l]
                patch([cut(a,b),cut(b,a),cut(b,c),cut(c,b),cut(c,a),cut(a,c)],0xfffdf3)
            }
        }
    }
}

func stadium(_ box:NSRect,_ right:Bool)->SCNView {
    let view=SCNView(frame:box)
    view.backgroundColor = .clear
    view.antialiasingMode = .multisampling4X
    let scene=SCNScene()
    view.scene=scene
    let camera=joint(scene.rootNode,150,105,360)
    camera.camera=SCNCamera()
    camera.camera!.zFar=600
    camera.camera!.usesOrthographicProjection=true
    camera.camera!.orthographicScale=105
    view.pointOfView=camera
    let stage=joint(scene.rootNode,right ? 247 : 53,6,0)
    stage.eulerAngles.x=0.12
    stage.eulerAngles.y=right ? -1.28 : 1.28
    for (i,p) in [V(-110,190,180),V(290,120,70),V(0,0,0)].enumerated(){
        let n=joint(scene.rootNode,p.x,p.y,p.z)
        n.light=SCNLight()
        n.light!.type=i==2 ? .ambient : .directional
        n.light!.intensity=[730,320,450][i]
        if i<2 {n.look(at:V(150,0,0))}
    }
    func paint(_ geo:SCNGeometry,_ tint:Int){
        let m=SCNMaterial()
        m.diffuse.contents=color(tint)
        m.specular.contents=NSColor(white:0.16,alpha:1)
        geo.materials=[m]
    }
    func rail(_ a:P3,_ b:P3,_ r:CGFloat,_ tint:Int){
        let mid=(a+b)/2
        let n=joint(stage,CGFloat(mid.x),CGFloat(mid.y),CGFloat(mid.z))
        let cylinder=SCNCylinder(radius:r,height:CGFloat(simd_distance(a,b)))
        cylinder.radialSegmentCount=24
        paint(cylinder,tint)
        n.geometry=cylinder
        n.simdOrientation=simd_quatf(from:P3(0,1,0),to:simd_normalize(b-a))
    }
    let white=0xf9fdff, blue=0x23528c
    rail(P3(-54,4.1,19),P3(54,4.1,19),1.1,0xcdffda)
    // The back, roof and side netting share one continuous diamond weave.
    let net=joint(stage,0,0,19)
    net.name="mesh"
    let tile=NSImage(size:NSSize(width:96,height:96))
    tile.lockFocus()
    color(0x123957).withAlphaComponent(0.105).setFill()
    NSRect(x:0,y:0,width:96,height:96).fill()
    let mesh=NSBezierPath()
    mesh.move(to:NSPoint(x:0,y:0));mesh.line(to:NSPoint(x:96,y:96))
    mesh.move(to:NSPoint(x:0,y:96));mesh.line(to:NSPoint(x:96,y:0))
    mesh.lineWidth=7
    color(0xe5f7ff).withAlphaComponent(0.84).setStroke()
    mesh.stroke()
    tile.unlockFocus()
    func sheet(_ across:CGFloat,_ up:CGFloat,_ at:(Float,Float)->P3){
        var verts=[V](),uv=[CGPoint](),tri=[Int32]()
        for i in 0...20 {
            for j in 0...28 {
                let x=Float(j)/28,y=Float(i)/20,p=at(x,y)
                verts.append(V(p.x,p.y,p.z))
                uv.append(CGPoint(x:CGFloat(x)*across,y:CGFloat(y)*up))
                if i<20 && j<28 {
                    let k=Int32(i*29+j)
                    tri += [k,k+1,k+29,k+1,k+30,k+29]
                }
            }
        }
        let g=SCNGeometry(sources:[SCNGeometrySource(vertices:verts),SCNGeometrySource(textureCoordinates:uv)],elements:[SCNGeometryElement(indices:tri,primitiveType:.triangles)])
        let m=SCNMaterial()
        m.lightingModel = .constant
        m.isDoubleSided=true
        m.diffuse.contents=tile
        m.diffuse.wrapS = .repeat
        m.diffuse.wrapT = .repeat
        m.diffuse.mipFilter = .linear
        m.writesToDepthBuffer=false
        g.materials=[m]
        net.addChildNode(Node(geometry:g))
    }
    func depth(_ u:Float)->Float { -46+20*u*u }
    sheet(7,4){u,v in P3(100*u-50,4+57*v,depth(v)-6*sin(.pi*u)*sin(.pi*v)) }
    sheet(7,2){u,v in P3(100*u-50,61+9*v-2*sin(.pi*v),-26+26*v) }
    for side:Float in [-1,1] {
        let x:Float=side*50
        sheet(3,4){u,v in P3(x,4+(57+9*u)*v,depth(v)*(1-u))}
        rail(P3(x,4,-27),P3(x,61,-7),1.55,blue)
        rail(P3(x,61,-7),P3(x,70,19),1.55,blue)
        rail(P3(x,4,-27),P3(x,4,19),1.5,blue)
        rail(P3(x,4,19),P3(x,63,19),3.75,white)
        rail(P3(x,4,19),P3(x,12,19),4.15,blue)
        rail(P3(x,12,19),P3(x,15,19),3.9,0x35ceec)
        for i in 0..<10 {
            func arc(_ k:Int)->P3 {
                let a=Float(k)*Float.pi/20
                return P3(side*(43+7*cos(a)),63+7*sin(a),19)
            }
            let p=arc(i)
            rail(p,arc(i+1),3.75,white)
            ball(stage,CGFloat(p.x),CGFloat(p.y),19,3.75,3.75,3.75,white)
        }
    }
    rail(P3(-50,61,-7),P3(50,61,-7),1.6,blue)
    rail(P3(-43,70,19),P3(43,70,19),3.75,white)
    return view
}

final class Butterfly {
    static let size:CGFloat=24
    let panel:NSPanel
    let insect=Node()
    var wings=[Node]()
    var age:CGFloat=0
    let origin:NSPoint
    static var palette=Int.random(in:0..<6)
    static let palettes=[[0x381753,0xf96a24,0xffd735],[0x122455,0x0b8fff,0x4dffe9],[0x571644,0xfa3292,0xffbfbc],[0x123835,0x00b780,0xd3ff50],[0x272059,0x8637ff,0xf4acff],[0x461934,0xe8264f,0xff923e]]
    let sneeze:CGFloat=10.1
    var release=NSPoint.zero
    var left=false
    let trail:CGFloat
    init(_ screen:NSRect,_ pet:NSRect){
        trail=pet.midX<screen.midX ? 1 : -1
        origin=NSPoint(x:trail>0 ? screen.minX-34 : screen.maxX+34,y:screen.minY+screen.height*CGFloat.random(in:0.28...0.65))
        Self.palette=(Self.palette+Int.random(in:1..<Self.palettes.count))%Self.palettes.count
        let palette=Self.palettes[Self.palette]
        let box=NSRect(x:0,y:0,width:Self.size,height:Self.size)
        panel=NSPanel(contentRect:box,styleMask:[.nonactivatingPanel,.borderless],backing:.buffered,defer:false)
        panel.backgroundColor = .clear
        panel.hasShadow=false
        panel.isOpaque=false
        panel.ignoresMouseEvents=true
        panel.level = .floating
        panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        let v=SCNView(frame:box)
        v.backgroundColor = .clear
        v.antialiasingMode = .multisampling4X
        let sc=SCNScene()
        v.scene=sc
        let cam=joint(sc.rootNode,0,0,4.3)
        cam.camera=SCNCamera()
        v.pointOfView=cam
        let fill=joint(sc.rootNode,0,0,0)
        fill.light=SCNLight()
        fill.light!.type = .ambient
        fill.light!.intensity=1000
        sc.rootNode.addChildNode(insect)
        ball(insect,0,0,0,0.10,0.58,0.095,0x321b47)
        ball(insect,0,0.44,0,0.13,0.13,0.12,0x252249)
        for side:CGFloat in [-1,1] {
            let wing=joint(insect,0,0,0)
            wings.append(wing)
            let path=NSBezierPath()
            path.move(to:NSPoint(x:0,y:0.08))
            path.curve(to:NSPoint(x:1.28,y:0.94),controlPoint1:NSPoint(x:0.46,y:1.02),controlPoint2:NSPoint(x:1.16,y:1.23))
            path.curve(to:NSPoint(x:0.83,y:-0.12),controlPoint1:NSPoint(x:1.32,y:0.54),controlPoint2:NSPoint(x:1.15,y:0.06))
            path.curve(to:NSPoint(x:0.05,y:-0.27),controlPoint1:NSPoint(x:1.15,y:-1.04),controlPoint2:NSPoint(x:0.17,y:-1.11))
            path.close()
            path.flatness=0.013
            for (size,tint) in [(1.0,palette[0]),(0.87,palette[1]),(0.62,palette[2])] {
                let shape=SCNShape(path:path,extrusionDepth:0.025)
                let mat=SCNMaterial()
                mat.diffuse.contents=color(tint)
                mat.isDoubleSided=true
                shape.materials=[mat]
                let layer=joint(wing,0,0,1-size)
                layer.geometry=shape
                layer.scale=V(side*size,size,0.4)
            }
            for j:CGFloat in [0,1,2] {
                ball(wing,side*(1.105-0.09*j),0.83-j*0.26,0.16,0.075,0.075,0.055,0xfff5da)
            }
            ball(wing,side*0.53,-0.48,0.31,0.141,0.127,0.05,palette[0])
            ball(insect,side*0.12,0.65,0,0.024,0.245,0.02,0x2e1c49).eulerAngles.z = -side*0.43
        }
        panel.contentView=v
        panel.setFrameOrigin(origin)
        panel.orderFrontRegardless()
    }
    func flutter(_ screen:NSRect,_ pet:NSRect,_ tip:NSPoint){
        let t=age, w=pet.width, size=Self.size
        let enter=ease(t/3.1), perch=ease((t-6.6)/1.42)
        let lead=trail*w*(0.72+0.21*sin(t*2.4))
        var x=origin.x*(1-enter)+(pet.midX+lead)*enter+sin(t*3.4)*w*0.15
        let hover=pet.minY+w*(0.96+0.17*sin(t*3.1)+0.06*cos(t*5))
        var y=origin.y*(1-enter)+hover*enter+sin(enter * .pi)*83
        x+=(max(screen.minX+size,min(screen.maxX-size,x))-x)*enter
        x+=(tip.x-x)*perch
        y+=(tip.y+size*0.14-y)*perch+sin(.pi*perch)*w*0.12
        let elapsed=max(0,t-sneeze)
        if t>=sneeze {
            if !left {left=true;release=NSPoint(x:x,y:y)}
            let jump=ease(elapsed/0.48)
            let depart=ease(elapsed/2.7)
            x=release.x+trail*w*(jump*0.75+jump*0.32*sin(elapsed*4.5)+depart*0.38)
            let top=screen.maxY-56
            y=release.y+(top-release.y)*depart+w*jump*(0.92+0.12*sin(elapsed*6))*(1-depart)
            panel.alphaValue=1-ease((elapsed-2.08)/0.57)
        }
        panel.setFrameOrigin(NSPoint(x:x-size/2,y:y-size/2))
        let pixel=size/4.96
        (panel.contentView as? SCNView)?.pointOfView?.position=V((panel.frame.midX-x)/pixel,(panel.frame.midY-y)/pixel,4.3)
        let resting=perch*(1-ease(elapsed/0.10))
        insect.eulerAngles.z = -trail*(0.5+0.24*cos(t*4))*(1-resting)
        let flap=(0.59+0.57*sin(24*t))*(1-resting)+(0.54+0.22*sin(5*t))*resting
        for (i,n) in wings.enumerated(){n.eulerAngles.y=(i==0 ? 1 : -1)*flap}
    }
}

final class PetView:SCNView {
    // Resolve the species before allocating Pip’s mesh.
    lazy var pet=Elephant(includeModel:species==0)
    var start=NSPoint.zero, origin=NSPoint.zero
    var dragging=false, pressed=false, paused=false
    var direction:CGFloat=1, phase:CGFloat=0, yaw:CGFloat=0, love:CGFloat=0
    var last=ProcessInfo.processInfo.systemUptime, rest:Double=0, nextStop:Double=0
    enum Action: Int { case auto, sit, walk, run, sleep }
    var action=Action.auto
    private var skippedPoseTime:CGFloat=0
    var idle:CGFloat=0, seated:CGFloat=0, asleep:CGFloat=0, sprint:CGFloat=0, duration:CGFloat=0
    var velocity:CGFloat=0, turnRate:CGFloat=0, remainderX:CGFloat=0
    var gait:CGFloat=0, glance:CGFloat=0, tilt:CGFloat=0
    var sitTime:CGFloat=0, napTime:CGFloat=0, wakeTime:CGFloat=0
    var rests=0
    var lids:CGFloat=0
    var gust=[Node]()
    var soundEnabled = !UserDefaults.standard.bool(forKey:"muteSneeze")
    lazy var sneezeSound=Bundle.main.url(forResource:"Achoo",withExtension:"wav").flatMap{NSSound(contentsOf:$0,byReference:false)}
    @objc func toggleSound(_ item:NSMenuItem){
        soundEnabled.toggle()
        item.state=soundEnabled ? .on : .off
        UserDefaults.standard.set(!soundEnabled,forKey:"muteSneeze")
        for p in family.pets {
            p.soundEnabled=soundEnabled
            if !soundEnabled {p.sneezeSound?.stop()}
        }
    }
    var visitor:Butterfly?
    var nextVisit=ProcessInfo.processInfo.systemUptime+Double.random(in:24...48)
    func flyAway(){
        for n in gust {n.isHidden=true}
        sneezeSound?.stop()
        visitor?.panel.orderOut(nil)
        visitor=nil
        nextVisit=last+Double.random(in:75...165)
    }
    @objc func visit(){
        clearToy()
        resetAction()
        meal=0
        if gust.isEmpty {
            for _ in 0..<7 {
                let streak=ball(pet.scene.rootNode,0,0,0,0.07,0.02,0.02,0xe3faff)
                streak.geometry?.firstMaterial?.lightingModel = .constant
                streak.isHidden=true
                gust.append(streak)
            }
        }
        nextLeap=last+2.87
        guard let screen=panel.screen ?? NSScreen.main else {return}
        visitor=Butterfly(screen.frame,panel.frame)
        nextStop=last+20
    }
    var autoSoccer = !UserDefaults.standard.bool(forKey:"noAutoSoccer")
    var nextMatch=ProcessInfo.processInfo.systemUptime+Double.random(in:120...240)
    @objc func toggleGames(_ item:NSMenuItem) {
        autoSoccer.toggle()
        for p in family.pets {
            p.autoSoccer=autoSoccer
            p.nextMatch=p.last+Double.random(in:120...240)
        }
        item.state=autoSoccer ? .on : .off
        UserDefaults.standard.set(!autoSoccer,forKey:"noAutoSoccer")
    }
    var following=false
    var meal:CGFloat=0
    var toy:NSPanel?
    var spinner=Node()
    var flight:CGFloat=0, launchX:CGFloat=0
    private var runUp:CGFloat?
    var goalWindow:NSPanel?
    var kickSide:CGFloat=1, ballX:CGFloat=0, roll:CGFloat=0, tap:CGFloat=1
    var shot:CGFloat = -1, shotFrom:CGFloat=0, ballBase:CGFloat=0
    var panel:NSPanel!
    func setup(){
        scene=pet.scene
        backgroundColor = .clear
        pointOfView=pet.camera
        antialiasingMode = .multisampling4X
        let h=CGFloat(projectPoint(V(0,4,0)).y-projectPoint(V(0,0,0)).y)
        if h>0 { pet.camera.camera!.orthographicScale *= h / (bounds.height*0.91) }
        pet.pose(0,0,0,0,0,false)
        if species==0 {pet.bendNose()}
    }
    var companion:Companion?
    var duckGoal:CGFloat?
    var duckLean:CGFloat=0
    var bellyRest:CGFloat=0
    var shower:CGFloat?
    var playX:CGFloat?
    var playSide:CGFloat=1,lookYaw:CGFloat=0,lookPitch:CGFloat=0,trunkLift:CGFloat=0
    var pursuing=false
    var focus:ObjectIdentifier?
    var interest=Interest.bird
    var playLook:CGFloat=0
    var jumpAge:CGFloat=2, nextLeap=ProcessInfo.processInfo.systemUptime+Double.random(in:3...10)
    var groupX:CGFloat?
    var socialSpeed:CGFloat?
    var dozing=false
    var wakeBeat:CGFloat?
    var nuzzle:CGFloat=0, snuggle:CGFloat=0
    @objc func chaseFriends(){family.social(.tag,manual:true)}
    @objc func cuddleFriends(){family.social(.nap,manual:true)}
    var watch:CGFloat=0, bounce:CGFloat=0
    var species=0
    @objc func choose(_ item:NSMenuItem) { family.show(item.tag) }
    @objc func playTogether(){ family.start(manual:true) }
    func launch(_ index:Int){
        species=index
        if index>0 {
            do {
                let c=try Companion(index==1 ? "Cat":"Dog")
                companion=c
                c.pose(0,0,0,0,0,0,0,V())
                pet.scene.rootNode.addChildNode(c.root)
                pet.root.isHidden=true
            } catch {NSApp.presentError(error);exit(EXIT_FAILURE)}
        }
        guard let r=NSScreen.main?.visibleFrame else {exit(EXIT_FAILURE)}
        panel=NSPanel(contentRect:NSRect(x:r.midX-50,y:r.minY,width:100,height:100),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.backgroundColor = .clear
        panel.isOpaque=false
        panel.hasShadow=false
        panel.level = .floating
        panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        panel.contentView=self
        let saved=CGFloat(UserDefaults.standard.double(forKey:index==0 ? "size":"size-\(index)"))
        if saved>=52 && saved<=220 { panel.setContentSize(NSSize(width:saved,height:saved)) }
        setup()
        menu=makeMenu(status:false)
    }
    @objc func quitPet(){ NSApp.terminate(nil) }
    func resetAction(){
        duckGoal=nil
        playX=nil;focus=nil
        if groupX != nil {family.finish()}
        if visitor != nil {flyAway()}
        action = .auto
        idle=0
        rest=0
        nextStop=last+5
    }
    @objc func performAction(_ item:NSMenuItem){
        clearToy()
        love=0
        meal=0
        resetAction()
        action=Action(rawValue:item.tag) ?? .auto
        duration=6
    }
    @objc func follow(_ sender:NSMenuItem){
        clearToy()
        resetAction()
        following.toggle()
        sender.state=following ? .on : .off
        rest=0
        nextStop=last+5
    }
    func clearToy(){
        handoffs=0;runUp=nil;touches=0;windup=0;strikeTime=1
        toy?.orderOut(nil)
        toy=nil
        goalWindow?.orderOut(nil)
        goalWindow=nil
        shot = -1
    }
    var feedTitle:String {["Give Sugarcane","Serve Milk","Serve Dog Food"][species]}
    @objc func feed(){
        resetAction()
        clearToy()
        love=0
        meal=Meal.duration
    }
    @objc func toss(){
        resetAction()
        clearToy()
        meal=0
        rest=0
        love=0
        guard let area=(panel.screen ?? NSScreen.main)?.visibleFrame else {return}
        launchX=panel.frame.midX
        kickSide=family.meadow.pond.enabled || launchX<=area.midX ? 1:-1
        // Near the right post, toss the ball back onto the field for a run-up.
        let finish=area.maxX-108-contactDistance
        let start=max(area.midX,finish-bounds.width*1.45)
        runUp=kickSide>0 && launchX>start ? start:nil
        nextLeap=last+1.1
        ballX=launchX
        ballBase=ground(at:launchX,area)
        roll=0
        tap=1
        flight=0
        nextMatch=last+Double.random(in:120...240)
        toy=makeBall(launchX,area.minY+bounds.height*0.36)
        pitch(area)
    }
    func makeBall(_ x:CGFloat,_ y:CGFloat)->NSPanel {
        let size=Soccer.ball
        let box=NSRect(x:0,y:0,width:size,height:size)
        let window=NSPanel(contentRect:box,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        window.isOpaque=false
        window.backgroundColor = .clear
        window.hasShadow=false
        window.ignoresMouseEvents=true
        window.level=panel.level
        window.collectionBehavior=panel.collectionBehavior
        let v=SCNView(frame:box)
        v.backgroundColor = .clear
        v.antialiasingMode = .multisampling4X
        let sc=SCNScene()
        v.scene=sc
        v.autoenablesDefaultLighting=true
        let cam=joint(sc.rootNode,0,0,2.35)
        cam.camera=SCNCamera()
        v.pointOfView=cam
        spinner=joint(sc.rootNode,0,0,0)
        cam.position.z=2.55
        let spin=soccerModel.clone()
        spinner.addChildNode(spin)
        spin.eulerAngles=V(0.38,0.23,0)
        let key=joint(sc.rootNode,-2,4,3)
        key.light=SCNLight()
        key.light!.type = .directional
        key.light!.intensity=990
        key.look(at:V())
        let fill=joint(sc.rootNode,0,0,0)
        fill.light=SCNLight()
        fill.light!.type = .ambient
        fill.light!.intensity=535
        window.contentView=v
        window.setFrameOrigin(NSPoint(x:x-size/2,y:y))
        window.orderFrontRegardless()
        return window
    }
    func placeBall(_ window:NSPanel,_ x:CGFloat,_ y:CGFloat){
        let origin=NSPoint(x:(x-window.frame.width/2).rounded(),y:y.rounded())
        if window.frame.origin != origin {window.setFrameOrigin(origin)}
        // Compensate for AppKit rounding the panel to whole pixels.
        let unit:CGFloat=2*2.55*tan(.pi/6)/window.frame.width
        spinner.position=V((x-window.frame.midX)*unit,(y-window.frame.minY)*unit,0)
    }
    func pitch(_ area:NSRect){
        let frame=NSRect(origin:NSPoint(x:kickSide>0 ? area.maxX-Soccer.goal.width : area.minX,y:area.minY),size:Soccer.goal)
        let win=NSPanel(contentRect:frame,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        win.hasShadow=false
        win.isOpaque=false
        win.backgroundColor = .clear
        win.ignoresMouseEvents=true
        win.level=panel.level
        win.collectionBehavior=panel.collectionBehavior
        win.contentView=stadium(NSRect(origin:.zero,size:frame.size),kickSide>0)
        goalWindow=win
        win.orderFrontRegardless()
        if let ball=toy {win.order(.above,relativeTo:ball.windowNumber)}
    }
    // Lead the ball with a short backswing, then ease back into the walk.
    var strikeTime:CGFloat=1, strikeSide:CGFloat=1, windup:CGFloat=0
    var contactDistance:CGFloat { bounds.width*(species==0 ? 0.345:0.25)+Soccer.ball*0.33 }
    func strike(_ side:CGFloat,_ t:CGFloat){
        strikeTime=t
        strikeSide=side
    }
    func poseStrike(){
        let t=strikeTime
        guard t<0.31 && t > -0.24 && hop>=1.23 && seated<0.15 else {return}
        let weight=ease((t+0.24)/0.21)*(1-ease((t-0.07)/0.24))
        let lift=1-ease((t+0.14)/0.14)
        let follow=ease(t/0.095)
        if let c=companion {
            c.bat(strikeSide,weight,lift,follow)
        } else {
            pet.sweepBall(strikeSide,weight,lift,follow)
        }
    }
    private var touches=0
    // Speeds are in pet widths per second. Let the ball roll clear before
    // the next approach, with a longer stalking beat before a kitten pounce.
    var ballPace:CGFloat {
        switch species {
        case 0:return 0.78
        case 1:return touches%2==1 ? 0.62+1.08*ease((tap-0.52)/0.36):1.43
        default:return 1.08+0.56*ease((tap-0.15)/0.32)
        }
    }
    func nudge(by player:PetView){
        touches+=1
        let speed:CGFloat
        switch player.species {
        case 0:speed=touches%2==0 ? 2.75:2.38
        case 1:speed=touches%2==0 ? 3.52:2.65
        default:speed=touches%2==0 ? 3.32:4.08
        }
        roll=speed*sqrt(player.bounds.width/bounds.width)
        tap=0
        windup=0
    }
    private(set) var handoffs=0
    var justKicked:Bool {toy != nil && tap==0 && touches>0 && shot<0 && handoffs<3}

    // Transfer the actual ball and goal windows. Only the receiver pursues
    // the rolling ball. The kicker finishes the follow-through in place.
    func passBall(to receiver:PetView,travel:CGFloat){
        guard let ball=toy,receiver.toy==nil else {return}
        receiver.clearToy()
        receiver.toy=ball
        receiver.goalWindow=goalWindow
        receiver.spinner=spinner
        receiver.kickSide=kickSide
        receiver.launchX=launchX
        receiver.ballX=ballX
        receiver.ballBase=ballBase
        receiver.flight=1
        receiver.tap=0
        receiver.handoffs=handoffs+1
        // Match the initial speed to the receiver's distance and rolling friction.
        receiver.roll=sqrt(2*4.1*travel/receiver.bounds.width)
        receiver.playX=nil
        receiver.focus=nil
        receiver.rest=0
        receiver.nextMatch=receiver.last+Double.random(in:120...240)
        toy=nil
        goalWindow=nil
        spinner=Node()
        rest=last+1.6
        if groupX != nil {groupX=panel.frame.midX}
    }
    func updateBall(_ dt:CGFloat,_ area:NSRect)->CGFloat {
        guard let window=toy else {return 0}
        let w=bounds.width
        let edge=kickSide>0 ? area.maxX : area.minX
        let finish=edge-kickSide*(108+contactDistance)
        let runner=panel.frame.midX
        let remaining=(finish-runner)*kickSide
        let radius=window.frame.width/2
        let base=ground(at:edge-kickSide*35,area)
        let goalOrigin=NSPoint(x:kickSide>0 ? edge-Soccer.goal.width : edge,y:base)
        if goalWindow?.frame.origin != goalOrigin {goalWindow?.setFrameOrigin(goalOrigin)}
        var height:CGFloat=0
        if let start=runUp {
            flight=min(1,flight+dt/0.78)
            let target=start+contactDistance
            ballX=launchX+(target-launchX)*flight*(2-flight)
            height=(1-flight)*(0.34+1.68*flight)
            ballBase+=(ground(at:ballX,area)-ballBase)*(1-exp(-dt*11))
            spinner.eulerAngles.z=(launchX-ballX)/radius
            placeBall(window,ballX,ballBase+w*height)
            if flight>=1 && abs(runner-start)<3 {
                runUp=nil
                launchX=ballX
            }
            return start
        }
        let gap=(ballX-runner)*kickSide-contactDistance
        let touching=windup>0 || abs(gap)<3
        if shot<0 && flight>=1 && dt>0 && touching && tap>0.35 &&
            seated<0.12 && yaw*kickSide>0.78 && (roll<0.15 || remaining<3) {
            let duration:CGFloat=species==0 ? 0.32:species==1 ? 0.18:0.22
            windup+=dt
            strike(kickSide,windup-duration)
            if windup>=duration {
                if remaining<3 {
                    shot=0
                    shotFrom=ballX
                } else {
                    nudge(by:self)
                    // Keep the contact frame visible before the ball rolls away.
                    return runner
                }
            }
        }
        if shot>=0 {
            shot+=dt
            let t=min(1,shot/0.43)
            let u=t*(1.48-0.48*t)
            ballX=shotFrom+(edge-kickSide*Soccer.netInset-shotFrom)*u
            height=0.08*u+0.23*sin(.pi*u)+0.11*sin(.pi*min(1,max(0,(shot-0.43)/0.29)))
            if shot>0.43 {
                let time=shot-0.43
                let mesh=(goalWindow?.contentView as? SCNView)?.scene?.rootNode.childNode(withName:"mesh",recursively:true)
                mesh?.scale.z=1+0.23*exp(-time*5)*sin(16*time)
                let fade=1-ease((time-0.57)/0.66)
                goalWindow?.alphaValue=fade
                window.alphaValue=fade
                if time>2.86 {
                    direction = -kickSide
                    clearToy()
                    rest=last+0.35
                    nextStop=last+7
                    return finish
                }
            }
        } else if flight<1 {
            flight=min(1,flight+dt/0.78)
            ballX=launchX+kickSide*w*1.29*flight*(2-flight)
            height=(1-flight)*(0.34+1.68*flight)
        } else {
            tap+=dt
            let before=roll
            roll=max(0,roll-4.1*dt)
            ballX+=kickSide*w*(before+roll)*0.5*dt
            let bounce:CGFloat=species==0 ? 0.035:species==1 ? 0.09:0.15
            height=bounce*sin(.pi*min(1,tap/0.32))
        }
        // Keep the last dribble outside the net until the shot starts.
        if shot<0 {
            let remainingSpace=max(0,(edge-launchX)*kickSide-108)
            ballX=launchX+kickSide*min(remainingSpace,(ballX-launchX)*kickSide)
        }
        spinner.eulerAngles.z=(launchX-ballX)/radius
        let groundY=ground(at:ballX,area)
        ballBase += (groundY-ballBase)*(1-exp(-dt*11))
        placeBall(window,ballX,ballBase+(shot>=0 ? 100:w)*height)
        // Approach the ball, not the net. A pause after contact lets the
        // striking limb recover before the next stride.
        if shot>=0 {return finish}
        if handoffs>0 && touches==0 && (ballX-runner)*kickSide<contactDistance && roll>0 {return runner}
        if flight<0.85 || tap<(species==1 ? 0.31:0.19) {return runner}
        return ballX-kickSide*contactDistance
    }
    var dock=CGRect.null
    var hop:CGFloat=2, hopOrigin:CGFloat=0, hopTarget:CGFloat=0
    var onDock=false
    func ground(at x:CGFloat,_ area:NSRect)->CGFloat {
        guard !dock.isNull else {return area.minY}
        let padding=bounds.width*0.26
        return x>dock.minX-padding && x<dock.maxX+padding ? dock.maxY : dock.minY
    }
    func climb(_ dt:CGFloat,_ area:NSRect,_ p:inout NSPoint){
        let w=bounds.width
        let surface=ground(at:p.x+w/2,area)
        let top=surface-w*0.022
        let above = !dock.isNull && surface==dock.maxY
        if above && !onDock && top-p.y>12 {
            hop=0
            hopOrigin=p.y
            hopTarget=top
        }
        onDock=above
        if !above {hop=2}
        if hop<1.23 {
            hop+=dt
            let first=max(0,min(1,(hop-0.12)/0.33))
            let leap=max(0,min(1,(hop-0.55)/0.47))
            let attempt=0.36*(hopTarget-hopOrigin)*4*first*(1-first)
            let clearance=max(w*0.52,(hopTarget-hopOrigin)*0.45)
            p.y=hopOrigin+attempt+(hopTarget-hopOrigin)*leap+clearance*4*leap*(1-leap)
        } else {
            p.y+=(top-p.y)*min(1,dt*12)
            if abs(p.y-top)<1 {p.y=top}
        }
    }
    @objc func pausePet(_ sender:NSMenuItem){
        clearToy()
        resetAction()
        paused.toggle()
        sender.title=paused ? "Resume walking" : "Pause walking"
    }
    @objc func bigger(){ resizePet(12) }
    @objc func smaller(){ resizePet(-12) }
    func resizePet(_ delta:CGFloat){
        playX=nil;focus=nil
        if family.mode==3 {
            family.resizeGroup(delta)
            return
        }
        let w=max(52,min(220,bounds.width+delta))
        applyWidth(w)
        UserDefaults.standard.set(Double(w),forKey:species==0 ? "size":"size-\(species)")
    }
    func applyWidth(_ w:CGFloat){
        guard bounds.width != w else {return}
        remainderX=0
        let mid=panel.frame.midX
        panel.setContentSize(NSSize(width:w,height:w))
        panel.setFrameOrigin(NSPoint(x:mid-w/2,y:panel.frame.minY))
    }
    @objc func petMe(){
        clearToy()
        resetAction()
        love=napTime>0.05 ? 0 : 1
        rest=ProcessInfo.processInfo.systemUptime+1.6 }
    override func acceptsFirstMouse(for event:NSEvent?)->Bool { true }
    override func mouseDown(with event:NSEvent){
        resetAction()
        pressed=true
        start=NSEvent.mouseLocation
        origin=panel.frame.origin
    }
    override func mouseDragged(with event:NSEvent){
        guard pressed else {return}
        let p=NSEvent.mouseLocation
        if hypot(p.x-start.x,p.y-start.y)>3 { dragging=true }
        if dragging { clearToy();remainderX=0;hop=2; panel.setFrameOrigin(NSPoint(x:origin.x+p.x-start.x,y:origin.y+p.y-start.y)) }
    }
    override func mouseUp(with event:NSEvent){
        guard pressed else {return}
        if !dragging {
            if event.modifierFlags.contains(.shift) { toss() }
            else if event.clickCount==2 {feed()} else {petMe()}
        }
        dragging=false
        pressed=false
    }
    override func rightMouseDown(with event:NSEvent){ menu=makeMenu(status:false);NSMenu.popUpContextMenu(menu!,with:event,for:self) }
    func step(now:Double,mouse:NSPoint,screen:NSScreen,area r:NSRect){
        let dt=CGFloat(max(0,min(now-last,0.07)))
        last=now
        strikeTime+=dt
        dock=family.docks.frame(on:screen,now:now)
        var p=panel.frame.origin
        let w=bounds.width
        let roaming = duckGoal==nil && playX==nil && groupX==nil && !following && action == .auto && !paused && !pressed && toy==nil && meal==0
        if let b=visitor {
            let cue=b.sneeze-0.42
            if soundEnabled && b.age<cue && b.age+dt>=cue {
                sneezeSound?.volume=0.55
                sneezeSound?.currentTime=0
                sneezeSound?.play()
            }
            b.age+=dt
            if b.age>16.05 {flyAway()}
        } else if roaming && autoSoccer && now>=nextMatch && now>rest && seated==0 && love==0 && hop>=1.23 {
            toss()
        } else if roaming && now>nextVisit && abs(velocity)>0.4 && hop>=1.23 {
            visit()
        } else if roaming && now>nextStop {
            rests += 1
            let pause=rests%5==0 ? Double.random(in:39...51) : (rests%2==0 ? Double.random(in:6...10) : Double.random(in:1.8...3.4))
            rest=now+pause
            nextStop=rest+Double.random(in:5...11)
            if Bool.random(){ direction *= -1 }
        }
        love=max(0,love-dt*0.97)
        if meal>0 && napTime<0.08 {
            meal=max(0,meal-dt)
            if meal==0 { petMe() }
        }
        let ballGoal=toy == nil ? nil:updateBall(hop<1.23 ? 0 : dt,r)
        let chasing=toy != nil
        let goal=ballGoal ?? groupX ?? playX ?? duckGoal ?? mouse.x
        let dx=(chasing ? goal : max(r.minX+w/2,min(r.maxX-w/2,goal)))-panel.frame.midX
        let excursion=action == .walk || action == .run
        if excursion {
            duration -= dt
            if duration<=0 { resetAction() }
        }
        let playing=visitor != nil
        if let b=visitor, b.age>1.6 {direction=b.trail}
        let tracking=duckGoal != nil || playX != nil || groupX != nil || (following && !excursion && !playing) || chasing
        let distance=tracking ? max(0,abs(dx)-(chasing || groupX != nil || duckGoal != nil ? 0 : 14)) : w
        let canMove=duckGoal != nil || playX != nil || groupX != nil || playing || chasing || excursion || (action == .auto && !paused && now>rest)
        // Separate start and stop distances so a hovering target cannot flip the stride.
        if playX==nil || distance<3 {pursuing=false}
        else if distance>max(10,w*0.19) {pursuing=true}
        let moving=(playX==nil || pursuing) && canMove && shot<0 && hop>=1.23 && !pressed && meal==0 && distance>2 && (!chasing || flight>0.36)
        idle = (playX != nil && interest == .ball) || duckGoal != nil || moving || pressed || love>0 || chasing || meal>0 ? 0 : idle+dt
        var nap=dozing || action == .sleep || (groupX==nil && action == .auto && idle>28)
        if species==0 && !nap && groupX==nil && !dragging && meal==0 && !chasing && !playing {
            family.meadow.pond.beginWake()
            nap=family.meadow.pond.waking
        }
        let sit=nap || action == .sit || (groupX==nil && idle>4) || meal>0
        // Keep each stage reversible if a click interrupts a nap.
        if nap && sitTime>0.94 {
            napTime=min(1,napTime+dt/2.65)
            wakeTime=0
        } else if !nap {
            if napTime>0.45 { wakeTime=1 }
            napTime=max(0,napTime-dt/1.13)
        }
        if napTime<=0.45 { wakeTime=max(0,wakeTime-dt/1.08) }
        if sit && abs(velocity)<0.18 {
            sitTime=min(1,sitTime+dt/1.02)
        } else if !sit && napTime<0.05 && wakeTime<0.34 {
            sitTime=max(0,sitTime-dt/0.78)
        }
        seated=ease(sitTime)
        asleep=ease((napTime-0.18)/0.82)
        let lidTarget=nap ? ease(napTime/0.57) : ease((napTime-0.62)/0.38)
        lids += (lidTarget-lids)*(1-exp(-dt*13))
        let beat=wakeBeat ?? -1
        let reach=ease((beat-1.29)/0.91)*(1-ease((beat-2.31)/0.86))
        let yawn=ease((beat-0.71)/0.78)*(1-ease((beat-1.82)/0.71))
        let stretch=wakeBeat==nil ? sin(.pi*wakeTime):reach
        let running=moving && seated<0.08
        if running && tracking {
            let next:CGFloat=dx>0 ? 1:-1
            if playX==nil || next==direction || abs(velocity)<0.12 {direction=next}
        }
        let edge=direction>0 ? r.maxX-w-p.x : p.x-r.minX
        if !tracking && !playing && edge<1.5 { direction *= -1 }
        let room=tracking ? distance : max(0,edge)
        var pace:CGFloat=chasing ? ballPace : action == .run ? 1.42 : (tracking ? 0.46+0.96*ease((distance/w-0.40)/1.65) : 0.46)
        if let b=visitor {
            let t=b.age
            pace=0.48*(1-ease((t-1.1)/0.65))+(0.72+0.2*sin(t*2.3))*ease((t-2.45)/0.85)*(1-ease((t-5.9)/0.85))
            if edge<w*0.72 {pace=0}
        }
        if duckGoal != nil {pace=min(1.42,(species==0 ? 66:90)/w)}
        if let rate=socialSpeed {pace=rate}
        // Brake before a turn, then accelerate as the body faces the new direction.
        let align=ease(yaw*direction/1.13)
        let braking=sqrt(max(0,2*4.4*room/w))
        let desired:CGFloat=running && (!tracking || direction*dx>0) ? direction*min(pace*align,braking,room*8/w) : 0
        let accel:CGFloat=abs(desired)>abs(velocity) ? 3.5 : 5.3
        velocity += max(-accel*dt,min(accel*dt,desired-velocity))
        if pressed || hop<1.23 { velocity=0; remainderX=0 }
        let turning=running && velocity*direction < -0.72
        // A pause is a glance over the shoulder, not a change of heading.
        let watching = !running && !nap && napTime==0 && wakeTime==0 && meal==0 &&
            groupX==nil && !playing && !chasing && hop>=1.23 && !pressed
        let watchingBall=playX != nil && interest == .ball
        let idleYaw:CGFloat=chasing ? kickSide*1.15:watchingBall ? (playLook<0 ? -1.06:1.06):(watching ? yaw:0.24*asleep)
        let target:CGFloat=shower != nil ? -1.32:groupX != nil && !running && !chasing ? watch : hop<1.23 ? yaw : shot>=0 ? kickSide*1.15*(1-ease((shot-0.51)/0.37)) : turning ? 0.85*yaw : (running ? 1.18*direction : idleYaw)
        let face=visitor.map{ease(($0.age-6.6)/1.3)*(1-ease(($0.age-11.6)/1.15))} ?? 0
        let puzzled=visitor.map{ease(($0.age-11.35)/1.2)*(1-ease(($0.age-15.45)/0.60))} ?? 0
        let error=yaw-((target+(direction*0.82-target)*face)*(1-puzzled))
        let omega:CGFloat=13
        let decay=exp(-omega*dt)
        let stepTurn=(turnRate+omega*error)*dt
        yaw=yaw-error+(error+stepTurn)*decay
        turnRate=(turnRate-omega*stepTurn)*decay
        let speed=abs(velocity)
        sprint += (ease((speed-0.55)/0.87)-sprint)*(1-exp(-dt*10))
        gait += (ease(speed/0.36)-gait)*(1-exp(-dt*16))
        // Step around the planted side as the shoulders lead a change of direction.
        let pivot=ease(abs(turnRate)/6)*(1-gait)*(pressed || hop<1.23 ? 0:1)
        phase += abs(turnRate)*dt*1.8*(1-gait)
        let run=(gait+0.51*pivot)*(1-seated)
        if !pressed {
            let delta=velocity*w*dt
            let travel=tracking && delta*dx>0 ? (dx>0 ? 1:-1)*min(distance,abs(delta)) : delta
            let exact=p.x+travel+remainderX
            p.x=exact
            // Tie the step cycle to distance, including fractional screen points.
            phase += abs(travel)*2*CGFloat.pi*4.4/(w*0.87*sin(1.18)*strideLength(sprint))
            p.x=max(r.minX,min(r.maxX-w,p.x))
            climb(dt,r,&p)
            let aligned=NSPoint(x:p.x.rounded(),y:p.y.rounded())
            if aligned != panel.frame.origin {panel.setFrameOrigin(aligned)}
            remainderX=p.x-panel.frame.origin.x
        }
        if !pressed {
            let frame=panel.frame
            let outside=hypot(mouse.x-frame.midX,mouse.y-frame.midY+w*0.09)>w*0.414
            if panel.ignoresMouseEvents != outside {panel.ignoresMouseEvents=outside}
        }

        // Keep input and wake decisions responsive, but update settled breathing
        // at 20 Hz. Preserve the time skipped by the kitten and puppy rigs.
        let poseTime=dt+skippedPoseTime
        if nap && asleep>=1 && !pressed && hop>=1.23 && abs(turnRate)<0.01 &&
           (snuggle==0 || snuggle==1) && poseTime<0.047 {
            skippedPoseTime=poseTime
            return
        }
        skippedPoseTime=0
        SCNTransaction.begin()
        SCNTransaction.animationDuration=0
        // Offset the camera for sub-point travel between integral window origins.
        pet.camera.position.x = -remainderX*4.4/w
        pet.pivotDirection=0.62*pivot*tanh(turnRate)
        pet.pose(now,phase,run,yaw,love,dragging,sit:seated,sleep:asleep,sprint:sprint,lids:max(lids,yawn),stretch:stretch)
        if hop<1.23 {
            let dip:CGFloat=exp(-pow((hop-0.11)/0.075,2))+1.35*exp(-pow((hop-0.50)/0.07,2))+0.78*exp(-pow((hop-1.04)/0.08,2))
            pet.root.scale.y *= 1-0.11*dip
            pet.head.eulerAngles.z += 0.14*sin(18*hop)
            pet.head.eulerAngles.x += 0.18*dip-0.19*sin(.pi*hop)
            for (i,leg) in pet.legs.enumerated(){leg.eulerAngles.x += 0.45*sin(25*hop)*sin(.pi*hop/1.23)*(i%2==0 ? 1 : -1)}
        } else if shot>=0.43 {
            pet.victory(shot-0.43,kickSide)
        }
        if species==0 {pet.cane.isHidden=meal<=0.32 || napTime>=0.08}
        if species==0 && meal>0 && napTime<0.08 {
            let lift=min(1,(Meal.duration-meal)*2.4,meal*2.4)
            let chew=pow(sin(meal*4.7),2)
            let size=min(1,(Meal.duration-meal)*5,max(0,meal-0.32)*0.61)
            pet.cane.scale=V(size,size,size)
            for (i,n) in pet.trunk.enumerated(){
                let bend:CGFloat=i==0 ? -0.32 : (i<5 ? -0.04 : -0.245)
                n.eulerAngles.x += (bend-0.018*chew-n.eulerAngles.x)*lift
                n.eulerAngles.z += (0.017-n.eulerAngles.z)*lift
            }
            for section in pet.trunk.suffix(6) { section.eulerAngles.z += lift*(0.038+0.014*chew) }
            pet.head.eulerAngles.x += lift*(0.17*chew)
            pet.cane.eulerAngles=V(0.14,0.18,-0.32+0.083*chew)
        }
        jumpAge+=dt
        let excited=duckGoal != nil || playX != nil || chasing || (visitor?.age ?? 20)<6 || (groupX != nil && family.activity == .tag)
        if !chasing && !(playX != nil && interest == .ball) && species>0 && jumpAge>0.8 && now>nextLeap && moving && seated<0.05 && abs(velocity)>0.31 {
            jumpAge=0
            nextLeap=now+(excited ? Double.random(in:1.2...2.2):Double.random(in:6...15))
        }
        let playingBall=chasing && shot<0 && hop>=1.23 && seated<0.1 && runUp==nil
        let bound=playingBall && species>0 && touches>0 && (species==2 || touches%2==1)
        let launch:CGFloat=species==1 ? 0.54:0.29
        let arc=bound ? pow(sin(.pi*ease((tap-launch)/0.42)),2):0
        let leap=max(pow(sin(.pi*min(1,jumpAge/0.49)),2),arc*(species==1 ? 0.83:0.5))
        pet.root.position.y+=0.38*leap
        pet.shadow.opacity*=1-0.7*leap
        let attention=1-exp(-dt*7)
        let pitchTarget:CGFloat=duckGoal != nil ? 0.16:playX==nil ? 0:(interest == .ball ? 0.14:-0.22)
        lookPitch+=(pitchTarget-lookPitch)*attention
        lookYaw+=((playX==nil ? 0:playLook)-lookYaw)*attention
        trunkLift+=((pitchTarget<0 ? 0.34:0)-trunkLift)*attention
        pet.head.eulerAngles.x+=lookPitch
        pet.head.eulerAngles.y+=lookYaw
        pet.trunk[0].eulerAngles.x-=trunkLift
        pet.head.eulerAngles.z+=nuzzle
        pet.head.eulerAngles.x+=abs(nuzzle)*0.37
        if bounce>0 {
            pet.root.position.y+=0.27*bounce
            pet.head.eulerAngles.x+=0.23*bounce
            pet.trunk[0].eulerAngles.x-=0.37*bounce
            pet.shadow.opacity*=1-0.45*bounce
        }
        let looking=duckGoal==nil && watching && playX==nil && !paused
        let cursor=looking && following
        let lift:CGFloat=cursor ? min(0.24,max(0,(mouse.y-panel.frame.midY)/900)):0.075
        let offset:CGFloat=cursor ? 0.15*tanh(dx/(0.4*w)):0
        let inward:CGFloat=(species==0 ? 0.34:0.43)*tanh(yaw*1.8)
        let blend=1-exp(-dt*(looking ? 5.5:8))
        tilt += ((looking ? lift:0)-tilt)*blend
        glance += ((looking ? offset-inward:0)-glance)*blend
        pet.head.eulerAngles.x -= tilt
        pet.head.eulerAngles.y += glance
        if let b=visitor {
            let t=b.age
            let gaze=ease((t-1.5)/1.2)*(1-ease((t-6.4)/1.1))
            let reach=pow(0.5+0.5*sin(t*3.8),2)*gaze
            let settle=ease((t-6.45)/1.18)*(1-ease((t-10.8)/1.38))
            let dtS=t-b.sneeze
            let inhale=ease((dtS+0.86)/0.74)*(1-ease((dtS+0.04)/0.15))
            let achoo=ease((dtS+0.035)/0.16)*(1-ease((dtS-0.14)/0.44))
            let twitch=0.032*sin(dtS*33)*inhale
            pet.head.eulerAngles.x += -gaze*0.21-0.11*reach-0.15*inhale+0.31*achoo
            pet.head.eulerAngles.z += 0.12*sin(t*3)*gaze+twitch
            pet.root.position.y += 0.08*reach
            pet.root.scale.y *= 1+0.04*inhale-0.095*achoo
            pet.shadow.opacity *= 1-0.27*reach
            for (i,n) in pet.trunk.enumerated(){
                let curl:CGFloat=i==0 ? -0.66 : (i<6 ? -0.028 : -0.24)
                n.eulerAngles.x += (curl-n.eulerAngles.x)*settle
                n.eulerAngles.z += ((i<6 ? 0.012 : 0.145)*b.trail-n.eulerAngles.z)*settle
            }
            pet.trunk[0].eulerAngles.x -= gaze*0.19+0.08*reach+0.20*inhale+0.33*achoo+twitch
            for eye in pet.eyes {eye.scale.y *= 1-0.93*max(achoo,inhale*0.65)}
            for (i,ear) in pet.ears.enumerated(){ear.eulerAngles.z += (i==0 ? 1 : -1)*(0.15*inhale-0.25*achoo)}
            // Track the departing butterfly, then check both sides and cock the head.
            let search=t-12.65
            let up=ease((dtS-0.48)/0.76)*(1-ease(search/0.48))
            let first=ease((search-0.22)/0.39)
            let second=ease((search-1.02)/0.43)
            let centre=ease((search-1.80)/0.42)
            let look=b.trail*(0.31*up-0.63*first+1.24*second-0.61*centre)
            let tiltHead=ease((search-2.07)/0.32)*(1-ease((search-2.9)/0.42))
            pet.head.eulerAngles.x -= 0.37*up+0.085*tiltHead
            pet.head.eulerAngles.y += look
            pet.head.eulerAngles.z += b.trail*(0.29*tiltHead)-0.12*look
            pet.trunk[0].eulerAngles.z += 0.19*look
            pet.trunk[0].eulerAngles.x -= 0.17*up
            let blink=exp(-pow((search-2.02)/0.067,2))+exp(-pow((search-2.28)/0.068,2))
            for eye in pet.eyes {eye.scale.y *= max(0.07,1-0.94*blink)}
            for (i,ear) in pet.ears.enumerated(){
                ear.eulerAngles.y += 0.22*look
                ear.eulerAngles.z += (i==0 ? -1 : 1)*0.18*tiltHead
            }

        }
        if species==0 {
            let prone:CGFloat=family.hugging ? 0:asleep
            bellyRest+=(prone-bellyRest)*(1-exp(-poseTime*10))
            if bellyRest<0.001 {bellyRest=0}
            let tuck:CGFloat=family.hugging && family.meadow.pond.nesting && family.meadow.pond.enabled ? asleep:0
            duckLean+=(tuck-duckLean)*(1-exp(-poseTime*4))
            pet.root.eulerAngles.y+=(-1.055-yaw)*duckLean
            pet.head.eulerAngles.y+=0.33*duckLean
            pet.head.position.z+=0.38*duckLean
            pet.body.position.z-=0.18*duckLean
        }
        if species==0 {
            if bellyRest>0 {pet.lieDown(bellyRest,now)}
            pet.bendNose()
            pet.wakePose(reach,yawn)
            if bellyRest>0 {
                for i in 0..<4 {
                    let foot=pet.joints[13+i]
                    foot.eulerAngles.x+=(i%2==0 ? -0.4:0.42)*ease(bellyRest)
                }
            }
            pet.curlTrunk(ease(bellyRest),0.12,-0.22,-0.58)
        }
        if let age=shower {pet.sprayPose(age)}
        if snuggle>0 && species==0,let nest=family.nest {pet.embrace(snuggle,nest)}
        if let other=companion {
            other.leap=leap
            let ready=bound ? ease((tap-0.08)/0.17)*(1-ease((tap-launch+0.1)/0.18)):0
            other.playBow=ready
            other.ballFocus=playingBall ? 1:0
            other.pillow=snuggle
            other.reach=reach;other.yawn=yawn
            let jump=max(0,pet.root.position.y-(0.039+0.045*sprint)*(0.5-0.5*cos(2*phase))*run-0.18*asleep)
            other.pose(poseTime,yaw,abs(velocity),seated,asleep,napTime<0.08 ? meal:0,jump,pet.head.eulerAngles)
        }
        poseStrike()
        if let b=visitor {
            let t=b.age
            let tip=companion?.nose ?? pet.snout.convertPosition(V(),to:nil)
            let dtS=t-b.sneeze
            for (i,n) in gust.enumerated(){
                let u=(dtS-0.012*CGFloat(i))/0.39
                n.isHidden=u<0 || u>1
                if n.isHidden {continue}
                let angle=0.28+CGFloat(i)*0.2
                let d=0.085+u*(0.49+0.11*CGFloat(i%3))
                n.position=V(tip.x+b.trail*d*cos(angle),tip.y+d*sin(angle),tip.z+0.12)
                n.eulerAngles.z=b.trail*angle
                n.opacity=1-u
                n.scale.x=0.043+0.078*sin(.pi*u)
            }
            let q=projectPoint(tip)
            if t<12.85 {
                b.flutter(screen.frame,panel.frame,NSPoint(x:panel.frame.minX+q.x,y:panel.frame.minY+q.y))
            } else if b.panel.isVisible { b.panel.orderOut(nil) }

        }
        SCNTransaction.commit()
    }
}
extension PetView: NSMenuDelegate {
    private func symbol(_ name:String)->NSImage? {
        let image=NSImage(systemSymbolName:name,accessibilityDescription:nil)?
            .withSymbolConfiguration(.init(pointSize:13,weight:.regular))
        image?.isTemplate=true
        return image
    }
    @discardableResult private func row(_ menu:NSMenu,_ title:String,_ icon:String,_ action:Selector?=nil)->NSMenuItem {
        let item=menu.addItem(withTitle:title,action:action,keyEquivalent:"")
        if !icon.isEmpty {item.image=symbol(icon)}
        if action != nil {item.target=self}
        menu.delegate=self
        return item
    }
    private func section(_ parent:NSMenu,_ title:String,_ icon:String)->NSMenu {
        let sub=NSMenu(title:title)
        row(parent,title,icon).submenu=sub
        return sub
    }
    private func controls(_ m:NSMenu){
        row(m,"Pet","heart",#selector(petMe))
        row(m,feedTitle,"fork.knife",#selector(feed))
        row(m,"Play Soccer","soccerball",#selector(toss))
        row(m,"Call a Butterfly","leaf",#selector(visit))
        m.addItem(.separator())
        let move=section(m,"Activity","figure.walk")
        for (i,title) in ["Automatic","Sit","Walk","Run","Sleep"].enumerated(){
            row(move,title,"",#selector(performAction)).tag=i
        }
        row(m,"Follow Cursor","cursorarrow",#selector(follow))
        row(m,"Pause Walking","pause",#selector(pausePet))
    }
    func makeMenu(status:Bool)->NSMenu {
        let menu=NSMenu(title:"Pip")
        menu.minimumWidth=208
        let names=["Pip","Maine Coon","Golden Retriever"]
        let icons=["pawprint","cat","dog"]
        let pick=section(menu,"Show Pets","rectangle.on.rectangle")
        for (i,title) in (names+["All Three"]).enumerated(){
            if i==3 {pick.addItem(.separator())}
            row(pick,title,"",#selector(choose)).tag=i
        }
        if family.canPlay(.tag) {
        let play=section(menu,"Play Together","sparkles")
        if family.canPlay(.soccer) {row(play,"Pass the Ball","soccerball",#selector(playTogether))}
        row(play,"Cat & Dog Chase","wind",#selector(chaseFriends))
        if family.canPlay(.nap) {row(play,"Cuddle Up & Sleep","moon.stars",#selector(cuddleFriends))}
        }
        menu.addItem(.separator())
        if status && family.mode==3 {
            for (i,p) in family.pets.enumerated() where family.enabled(i){
                p.controls(section(menu,names[i],icons[i]))
            }
        } else {controls(menu)}
        menu.addItem(.separator())
        let size=section(menu,"Pet Size","arrow.up.left.and.arrow.down.right")
        row(size,"Larger","plus",#selector(bigger)).keyEquivalent="="
        row(size,"Smaller","minus",#selector(smaller)).keyEquivalent="-"
        let settings=section(menu,"Settings","gearshape")
        row(settings,"Automatic Soccer","",#selector(toggleGames))
        row(settings,"Sneeze Sound","",#selector(toggleSound))
        menu.addItem(.separator())
        row(menu,"Quit Pip","power",#selector(quitPet)).keyEquivalent="q"
        return menu
    }
    func menuNeedsUpdate(_ menu:NSMenu){
        for item in menu.items {
            guard let command=item.action else {continue}
            switch command {
            case #selector(choose): item.state=family.visible==(item.tag==3 ? 7:1<<item.tag) ? .on:.off
            case #selector(performAction): item.state=item.tag==action.rawValue ? .on:.off
            case #selector(toggleSound): item.state=soundEnabled ? .on:.off
            case #selector(toggleGames): item.state=autoSoccer ? .on:.off
            case #selector(follow): item.state=following ? .on:.off
            case #selector(pausePet):
                item.title=paused ? "Resume Walking":"Pause Walking"
                item.image=symbol(paused ? "play":"pause")
            default:break
            }
        }
    }
}

let app=NSApplication.shared
let family=Family()
app.setActivationPolicy(.accessory)
#if PIP_TESTS
runChecks()
#else
if CommandLine.arguments.count>2 && CommandLine.arguments[1]=="--preview" {
    let v=PetView(frame:NSRect(x:0,y:0,width:420,height:420))
    v.setup()
    v.pet.pose(0,0,0,0,0,false,sit:1)
    v.pet.bendNose()
    let img=v.snapshot()
    let rep=NSBitmapImageRep(data:img.tiffRepresentation!)!
    try! rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:CommandLine.arguments[2]))
} else if NSRunningApplication.runningApplications(withBundleIdentifier:Bundle.main.bundleIdentifier ?? "local.pip.friends").count<=1 {
    family.launch()
    app.run()
}
#endif
