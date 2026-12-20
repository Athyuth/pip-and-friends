import Cocoa
import IOKit
import SceneKit

// Use deltas across all cores, so 100% means the entire machine is busy.
final class MacLoad {
    private var previous:[UInt32]?
    private var devices=[io_service_t]()
    private var nextDiscovery:TimeInterval=0

    deinit { for device in devices { IOObjectRelease(device) } }

    func cpu()->Double? {
        var info=host_cpu_load_info()
        var count=mach_msg_type_number_t(MemoryLayout.size(ofValue:info)/MemoryLayout<integer_t>.size)
        let capacity=Int(count)
        let host=mach_host_self()
        defer {mach_port_deallocate(mach_task_self_,host)}
        let result=withUnsafeMutablePointer(to:&info){ pointer in
            pointer.withMemoryRebound(to:integer_t.self,capacity:capacity){
                host_statistics(host,HOST_CPU_LOAD_INFO,$0,&count)
            }
        }
        guard result==KERN_SUCCESS else {previous=nil;return nil}
        let c=info.cpu_ticks
        let ticks=[c.0,c.1,c.2,c.3]
        defer {previous=ticks}
        guard let old=previous else {return nil}
        let delta=zip(ticks,old).map{Double($0 &- $1)}
        let total=delta.reduce(0,+)
        guard total>0 else {return nil}
        return 100*(total-delta[Int(CPU_STATE_IDLE)])/total
    }

    // Some GPU drivers do not publish this counter. Missing samples are unknown.
    func gpu(_ now:TimeInterval)->Double? {
        if now>=nextDiscovery {
            nextDiscovery=now+60
            var iterator:io_iterator_t=0
            if IOServiceGetMatchingServices(kIOMainPortDefault,IOServiceMatching("IOAccelerator"),&iterator)==KERN_SUCCESS {
                defer {IOObjectRelease(iterator)}
                for device in devices {IOObjectRelease(device)}
                devices.removeAll()
                while true {
                    let device=IOIteratorNext(iterator)
                    if device==0 {break}
                    devices.append(device)
                }
            }
        }
        return devices.compactMap { device -> Double? in
            guard let stats=IORegistryEntryCreateCFProperty(device,"PerformanceStatistics" as CFString,kCFAllocatorDefault,0)?.takeRetainedValue() as? NSDictionary,
                  let value=stats["Device Utilization %"] as? NSNumber,
                  (0...100).contains(value.doubleValue) else {return nil}
            return value.doubleValue
        }.max()
    }
}

struct LoadLimit {
    private var cpuSince:TimeInterval?
    private var gpuSince:TimeInterval?
    private var last:TimeInterval?
    mutating func reached(cpu:Double?,gpu:Double?,now:TimeInterval)->Bool {
        // Do not count a sleep, a stalled run loop or alternating CPU/GPU spikes.
        if let last=last,now-last>1.8 || now<last {cpuSince=nil;gpuSince=nil}
        last=now
        cpuSince=(cpu ?? 0)>85 ? (cpuSince ?? now):nil
        gpuSince=(gpu ?? 0)>85 ? (gpuSince ?? now):nil
        return now-(cpuSince ?? now)>=3 || now-(gpuSince ?? now)>=3
    }
}

final class LoadGuard {
    private var limit=LoadLimit()
    private var timer:DispatchSourceTimer?
    private var overlays=[NSPanel]()
    private(set) var exiting=false

    func start(){
        guard timer==nil,!exiting else {return}
        // Serial sampling keeps hardware reads off the animation thread.
        // Wall time detects sleep gaps even when system uptime stops advancing.
        let queue=DispatchQueue(label:"Pip.load",qos:.utility)
        let source=DispatchSource.makeTimerSource(queue:queue)
        let meter=MacLoad()
        source.schedule(deadline:.now(),repeating:.seconds(1),leeway:.milliseconds(30))
        source.setEventHandler { [weak self] in
            let stamp=Date.timeIntervalSinceReferenceDate
            let cpu=meter.cpu()
            let gpu=meter.gpu(ProcessInfo.processInfo.systemUptime)
            DispatchQueue.main.async { [weak self] in
                let delay=Date.timeIntervalSinceReferenceDate-stamp
                guard delay>=0 && delay<1 else {return}
                self?.sample(cpu:cpu,gpu:gpu,now:stamp)
            }
        }
        timer=source
        source.resume()
    }

    deinit {timer?.cancel()}

    func sample(cpu:Double?,gpu:Double?,now:TimeInterval){
        guard !exiting,limit.reached(cpu:cpu,gpu:gpu,now:now) else {return}
        exiting=true
        timer?.cancel()
        timer=nil
        family.updateTimer()
        family.dashboard.popover.performClose(nil)
        family.status.button?.isEnabled=false
        let panels=family.pets.compactMap{$0.panel}+family.flock.birds.map{$0.panel}
        // Do not fade unrelated system or settings panels.
        let props=family.pets.flatMap { [$0.toy,$0.goalWindow,$0.visitor?.panel] }
        let extras=[family.ball,family.flock.branch,family.meadow.panel]
        let windows=(panels+(props+extras).compactMap{$0}).filter{$0.isVisible}
        // Stop all simulation first. Only snapshot our own small character views.
        for panel in panels where panel.isVisible {
            if let view=panel.contentView as? SCNView,let overlay=scatter(view,at:panel) {
                overlays.append(overlay)
                panel.orderOut(nil)
            }
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration=0.64
            for window in windows where window.isVisible {
                window.ignoresMouseEvents=true
                window.animator().alphaValue=0
            }
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+(windows.isEmpty ? 0:1.35)){
            NSApp.terminate(nil)
        }
    }

    // Share one texture per pet across a bounded grid of drifting fragments.
    private func scatter(_ view:SCNView,at panel:NSPanel)->NSPanel? {
        guard let image=view.snapshot().cgImage(forProposedRect:nil,context:nil,hints:nil) else {return nil}
        let r=panel.frame
        let overlay=NSPanel(contentRect:r.insetBy(dx:-80,dy:-80),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        overlay.isOpaque=false
        overlay.backgroundColor = .clear
        overlay.hasShadow=false
        overlay.ignoresMouseEvents=true
        overlay.level=panel.level
        overlay.collectionBehavior=panel.collectionBehavior
        let container=NSView(frame:NSRect(origin:.zero,size:overlay.frame.size))
        container.wantsLayer=true
        overlay.contentView=container
        let n=min(12,max(5,Int(r.width/10)))
        let step=1/CGFloat(n)
        let dx=r.minX-overlay.frame.minX,dy=r.minY-overlay.frame.minY
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let start=CACurrentMediaTime()
        for row in 0..<n {
            for column in 0..<n {
                let x=CGFloat(column)*step,y=CGFloat(row)*step
                let tile=CALayer()
                tile.contents=image
                tile.contentsRect=CGRect(x:x,y:1-y-step,width:step,height:step)
                tile.frame=CGRect(x:dx+x*r.width,y:dy+y*r.height,width:step*r.width,height:step*r.height)
                container.layer?.addSublayer(tile)
                let motion=CABasicAnimation(keyPath:"position")
                motion.fromValue=tile.position
                motion.toValue=CGPoint(x:tile.position.x+CGFloat.random(in:14...65),y:tile.position.y+CGFloat.random(in:19...73))
                let shrink=CABasicAnimation(keyPath:"transform.scale")
                shrink.fromValue=1;shrink.toValue=0.06
                let fade=CABasicAnimation(keyPath:"opacity")
                fade.fromValue=1;fade.toValue=0
                let group=CAAnimationGroup()
                group.animations=[motion,shrink,fade]
                group.duration=Double.random(in:0.45...0.70)
                group.beginTime=start+0.35*(1-x)+0.12*(1-y)+Double.random(in:0...0.11)
                group.timingFunction=CAMediaTimingFunction(name:.easeIn)
                group.fillMode = .forwards
                group.isRemovedOnCompletion=false
                tile.add(group,forKey:"scatter")
            }
        }
        CATransaction.commit()
        overlay.orderFrontRegardless()
        return overlay
    }
}
