import Cocoa
import ServiceManagement

private final class PetButton:NSButton {
    var tint=NSColor.secondaryLabelColor
    private var hover:NSTrackingArea?
    private var inside=false
    override func updateTrackingAreas(){
        super.updateTrackingAreas()
        if let old=hover {removeTrackingArea(old)}
        let area=NSTrackingArea(rect:.zero,options:[.activeAlways,.mouseEnteredAndExited,.inVisibleRect],owner:self)
        addTrackingArea(area)
        hover=area
    }
    override func mouseEntered(with event:NSEvent){inside=true;needsDisplay=true}
    override func mouseExited(with event:NSEvent){inside=false;needsDisplay=true}
    override func draw(_ rect:NSRect){
        tint.withAlphaComponent(isHighlighted ? 0.24 : inside ? 0.16 : title.isEmpty ? 0.066:0.10).setFill()
        let r:CGFloat=title.isEmpty ? bounds.height/2:10
        NSBezierPath(roundedRect:bounds,xRadius:r,yRadius:r).fill()
        super.draw(rect)
    }
}

extension PetView {
    var tuckedIn:Bool {dozing || action == .sleep || (groupX==nil && asleep>0.45)}
    var activityLabel:String {
        if !family.enabled(species) {return "Hidden"}
        if playX != nil {return interest.rawValue}
        if dragging {return "Being carried"}
        if hop<1.23 {return "Hopping up"}
        if let beat=wakeBeat,beat<3.2 {
            if beat<0.72 {return "Waking up"}
            return beat<2.03 ? "Yawning":"Stretching"
        }
        if groupX != nil {
            switch family.activity {
            case .soccer:
                if family.stage==2 {
                    if toy==nil {return "Watching the ball"}
                    if shot>=0.43 {return "Celebrating"}
                    return handoffs>0 && tap<0.85 ? "Taking over":"Dribbling"
                }
                return family.stage==0 ? "Joining the game":family.stage==1 ? "Passing the ball":"Celebrating"
            case .tag:
                if family.stage==2 {
                    return family.team[family.side>0 ? 0:1] === self ? "Giving chase":"Leading the chase"
                }
                return family.stage==3 ? "Celebrating":"Playing tag"
            case .nap:
                if family.stage==0 {return "Gathering for a nap"}
                if wakeBeat != nil {return "Waiting for friends"}
                if asleep>0.85 {return snuggle>0.8 && species==0 ? "Hugging the kitten":"Fast asleep"}
                return "Snuggling in"
            }
        }
        if let b=visitor {
            if b.age>b.sneeze+0.6 {return "Looking around"}
            if b.age>b.sneeze-0.5 {return "Sneezing"}
            return b.age>7 ? "Butterfly visit":"Chasing a butterfly"
        }
        if toy != nil {return shot>0.43 ? "Celebrating":"Playing soccer"}
        if meal>0 {return ["Eating sugarcane","Drinking milk","Eating kibble"][species]}
        if love>0 {return "Feeling loved"}
        if tuckedIn {return asleep>0.86 ? "Fast asleep":"Settling down"}
        if napTime>0 || wakeTime>0 {return "Waking up"}
        if following && !paused && action == .auto {return "Following you"}
        if abs(velocity)>0.07 {return abs(velocity)>0.91 ? "Running":"Walking"}
        if paused {return "Paused"}
        return seated>0.4 ? "Sitting":"Resting"
    }
}

final class PetDashboard:NSViewController {
    let popover=NSPopover()
    private var timer:Timer?
    private let names=["Pip","Maine Coon","Golden Retriever"]
    private var labels=[NSTextField]()
    private var buttons=[[PetButton]]()
    private var faces=[NSButton]()
    private var duckCount:NSTextField!
    private var pondLabel:NSTextField!
    private var birdCount:NSTextField!
    private var birdLabel:NSTextField!
    private let all=NSButton()
    private let loginSwitch=NSSwitch()
    private let area=NSRect(x:0,y:0,width:362,height:510)

    private func refreshLogin(){
        let status=SMAppService.mainApp.status
        loginSwitch.state=status == .enabled ? .on:.off
        loginSwitch.toolTip=status == .requiresApproval ? "Approve Pip in Login Items":"Open Pip when you log in to this Mac"
    }

    @objc private func changeLogin(_ sender:NSSwitch){
        let service=SMAppService.mainApp
        let enable=sender.state == .on
        defer {refreshLogin()}
        do {
            if enable {
                if service.status == .notRegistered {try service.register()}
            } else {
                try service.unregister()
            }
            if enable && service.status != .enabled {
                SMAppService.openSystemSettingsLoginItems()
            }
        } catch {
            popover.performClose(nil)
            let alert=NSAlert()
            alert.messageText="Couldn’t change Launch at Login"
            alert.informativeText=error.localizedDescription
            alert.addButton(withTitle:"Open Login Items")
            alert.addButton(withTitle:"Cancel")
            if alert.runModal() == .alertFirstButtonReturn {
                SMAppService.openSystemSettingsLoginItems()
            }
        }
    }

    @objc func toggle(_ sender:NSStatusBarButton){
        if NSApp.currentEvent?.type == .rightMouseUp {
            popover.performClose(nil)
            fullMenu().popUp(positioning:nil,at:NSPoint(x:0,y:sender.bounds.maxY),in:sender)
            return
        }
        if popover.isShown {popover.performClose(nil);return}
        popover.behavior = .transient
        popover.contentViewController=self
        popover.contentSize=area.size
        popover.show(relativeTo:sender.bounds,of:sender,preferredEdge:.minY)
        popover.contentViewController?.view.window?.makeKey()
    }
    private func fullMenu()->NSMenu {
        family.pets[family.mode==3 ? 0:family.mode].makeMenu(status:true)
    }
    override func viewWillAppear(){
        super.viewWillAppear()
        refreshLogin()
        refresh()
        timer?.invalidate()
        timer=Timer.scheduledTimer(withTimeInterval:0.2,repeats:true){[weak self] _ in self?.refresh()}
    }
    override func viewDidDisappear(){
        super.viewDidDisappear()
        timer?.invalidate();timer=nil
    }
    private func text(_ string:String,_ x:CGFloat,_ y:CGFloat,_ width:CGFloat,_ size:CGFloat,_ weight:NSFont.Weight)->NSTextField {
        let label=NSTextField(labelWithString:string)
        label.font=NSFont.systemFont(ofSize:size,weight:weight)
        label.lineBreakMode = .byTruncatingTail
        label.frame=NSRect(x:x,y:y,width:width,height:ceil(size*1.36))
        view.addSubview(label)
        return label
    }
    private func icon(_ name:String,_ size:CGFloat=13)->NSImage?{
        let img=NSImage(systemSymbolName:name,accessibilityDescription:nil)?.withSymbolConfiguration(.init(pointSize:size,weight:.medium))
        img?.isTemplate=true
        return img
    }
    @discardableResult private func button(_ tag:Int,_ symbol:String,_ hint:String,_ tint:NSColor,_ x:CGFloat,_ y:CGFloat,_ title:String="")->PetButton {
        let b=PetButton(frame:NSRect(x:x,y:y,width:title.isEmpty ? 28:78,height:title.isEmpty ? 28:34))
        b.isBordered=false;b.bezelStyle = .regularSquare
        b.title=title;b.font=NSFont.systemFont(ofSize:12,weight:.medium)
        b.image=icon(symbol)
        b.imagePosition=title.isEmpty ? .imageOnly:.imageLeading
        b.imageHugsTitle=true
        b.tint=tint;b.contentTintColor=title.isEmpty ? tint:.labelColor
        b.tag=tag;b.target=self;b.action=#selector(tapped(_:))
        b.toolTip=hint;b.setAccessibilityLabel(hint)
        view.addSubview(b)
        return b
    }
    private func divider(_ y:CGFloat,_ x:CGFloat){
        let line=NSBox(frame:NSRect(x:x,y:y,width:344-x,height:1))
        line.boxType = .separator
        view.addSubview(line)
    }
    override func loadView(){
        view=NSView(frame:area)
        _=text("Pip & Friends",16,367,144,16,.semibold)
        all.frame=NSRect(x:226,y:367,width:83,height:28)
        all.bezelStyle = .rounded
        all.controlSize = .small
        all.tag=98;all.target=self;all.action=#selector(tapped(_:))
        view.addSubview(all)
        button(99,"gearshape","Settings and all controls",.secondaryLabelColor,316,367)
        button(94,"minus","Smaller",.secondaryLabelColor,164,367)
        button(95,"plus","Larger",.secondaryLabelColor,195,367)
        divider(355,18)
        for (i,file) in ["Pip","Maine-Coon","Golden-Retriever"].enumerated(){
            let y:CGFloat=321-CGFloat(i)*66
            let face=NSButton(frame:NSRect(x:16,y:y-26,width:52,height:52))
            face.wantsLayer=true
            face.layer?.cornerRadius=26
            face.layer?.masksToBounds=true
            face.layer?.backgroundColor=[NSColor.systemBlue,NSColor.systemPurple,NSColor.systemOrange][i].withAlphaComponent(0.17).cgColor
            face.isBordered=false;face.title=""
            face.imagePosition = .imageOnly
            face.tag=80+i;face.target=self;face.action=#selector(tapped(_:))
            face.imageScaling = .scaleProportionallyUpOrDown
            face.image=NSImage(contentsOf:Bundle.main.resourceURL!.appendingPathComponent("Portraits/"+file+".png"))
            view.addSubview(face);faces.append(face)
            _=text(names[i],78,y+1,131,13,.semibold)
            let label=text("",78,y-17,134,11.5,.regular)
            label.textColor = .secondaryLabelColor
            labels.append(label)
            let n=names[i]
            buttons.append([
                button(i*10,"heart.fill","Pet "+n,.systemPink,216,y-14),
                button(i*10+1,"fork.knife",family.pets[i].feedTitle+" — "+n,.systemOrange,249,y-14),
                button(i*10+2,"moon.fill","Sleep",.systemIndigo,282,y-14),
                button(i*10+3,"ellipsis","More for "+n,.secondaryLabelColor,315,y-14)
            ])
            if i<2 {divider(y-33,78)}
        }
        divider(155,78)
        let bird=button(83,"bird.fill","Show or hide bluebirds",.systemBlue,16,97)
        bird.frame.size=NSSize(width:52,height:52)
        bird.image=icon("bird.fill",26)
        _=text("Bluebirds",78,125,65,13,.semibold)
        button(88,"minus","Remove a bird",.secondaryLabelColor,143,120)
        birdCount=text("",171,125,14,13,.medium)
        birdCount.alignment = .center
        button(89,"plus","Add a bird",.secondaryLabelColor,185,120)
        birdLabel=text("",78,103,134,11.5,.regular)
        birdLabel.textColor = .secondaryLabelColor
        button(84,"wind","Fly around",.systemBlue,216,109)
        button(85,"sparkles","Play with pets",.systemOrange,249,109)
        button(86,"moon.fill","Rest on branch",.systemIndigo,282,109)
        button(87,"power","Toggle birds",.secondaryLabelColor,315,109)
        // Keep the group controls at the bottom and reserve one pet row.
        for v in view.subviews {v.frame.origin.y+=66}
        divider(155,78)
        let duck=button(100,"water.waves","Show or hide the pond",.systemTeal,16,97)
        duck.frame.size=NSSize(width:52,height:52)
        duck.image=nil
        duck.imagePosition = .noImage
        duck.title="🐥"
        duck.font=NSFont.systemFont(ofSize:26)
        _=text("Ducklings",78,125,68,13,.semibold)
        button(101,"minus","Remove a duckling",.secondaryLabelColor,143,120)
        duckCount=text("",171,125,14,13,.medium)
        duckCount.alignment = .center
        button(102,"plus","Add a duckling",.secondaryLabelColor,185,120)
        pondLabel=text("",78,103,134,11.5,.regular)
        pondLabel.textColor = .secondaryLabelColor
        button(103,"water.waves","Return to the pond for a swim",.systemTeal,216,109)
        button(104,"figure.walk","Go for a walk across the grass",.systemIndigo,249,109)
        button(105,"leaf.fill","Feed peas",.systemGreen,282,109)
        button(106,"power","Toggle ducklings and pond",.secondaryLabelColor,315,109)
        divider(89,18)
        text("Together",18,62,190,12,.medium).textColor = .secondaryLabelColor
        button(90,"soccerball","Pass the ball together",.systemBlue,17,17,"Soccer")
        button(91,"wind","Cat and dog chase",.systemTeal,100,17,"Chase")
        button(92,"moon.stars.fill","Cuddle up and sleep",.systemIndigo,183,17,"Cuddle")
        button(93,"fork.knife","Feed all visible pets",.systemOrange,266,17,"Feed All")
        for v in view.subviews {v.frame.origin.y+=34}
        divider(35,18)
        text("Launch at Login",18,10,250,11,.regular).textColor = .secondaryLabelColor
        loginSwitch.controlSize = .mini
        loginSwitch.sizeToFit()
        loginSwitch.frame.origin=NSPoint(x:344-loginSwitch.frame.width,y:round(18-loginSwitch.frame.height/2))
        loginSwitch.setAccessibilityLabel("Launch at Login")
        loginSwitch.target=self
        loginSwitch.action=#selector(changeLogin(_:))
        view.addSubview(loginSwitch)
    }
    func refresh(){
        guard labels.count==3 else {return}
        let status=family.flock.label
        if birdLabel.stringValue != status {birdLabel.stringValue=status}
        let count=family.flock.birds.count
        if birdCount.integerValue != count {birdCount.integerValue=count}
        for case let b as NSButton in view.subviews where b.tag==88 || b.tag==89 {
            b.isEnabled=b.tag==88 ? count>1:count<family.flock.limit
        }
        for case let b as NSButton in view.subviews where (83...86).contains(b.tag) {
            b.isEnabled=b.tag==83 || (family.flock.enabled && (b.tag != 85 || family.visible != 0))
            b.alphaValue=family.flock.enabled ? 1:0.42
        }
        let pond=family.meadow.pond
        if duckCount.integerValue != pond.count {duckCount.integerValue=pond.count}
        if pondLabel.stringValue != pond.status {pondLabel.stringValue=pond.status}
        for case let b as NSButton in view.subviews where (100...106).contains(b.tag) {
            switch b.tag {
            case 100: b.alphaValue=pond.enabled ? 1:0.42
            case 101: b.isEnabled=pond.count>1
            case 102: b.isEnabled=pond.count<pond.limit
            case 103...105: b.isEnabled=pond.enabled
            default: break
            }
        }
        all.title=family.allHidden ? "Show All":"Hide All"
        for case let b as NSButton in view.subviews where (90...93).contains(b.tag) {
            b.isEnabled=b.tag==93 ? (family.visible != 0 || pond.enabled) : family.canPlay(b.tag==91 ? .tag:.soccer)
            b.alphaValue=b.isEnabled ? 1:0.46
        }
        for (i,p) in family.pets.enumerated(){
            let hidden = !family.enabled(i)
            let tip=(hidden ? "Show ":"Hide ")+names[i]
            if faces[i].toolTip != tip {faces[i].toolTip=tip;faces[i].setAccessibilityLabel(tip)}
            faces[i].alphaValue=hidden ? 0.48:1
            let activity=p.activityLabel
            if labels[i].stringValue != activity {labels[i].stringValue=activity}
            let b=buttons[i][2]
            let hint=hidden ? tip:(p.tuckedIn ? "Wake ":"Put to sleep — ")+names[i]
            if b.toolTip != hint {
                b.toolTip=hint;b.setAccessibilityLabel(hint)
                b.image=icon(hidden ? "plus":p.tuckedIn ? "sun.max.fill":"moon.fill")
            }
            for j in [0,1,3] {buttons[i][j].isEnabled = !hidden}
        }
    }
    @objc private func tapped(_ sender:NSButton){
        let tag=sender.tag
        let pond=family.meadow.pond
        if tag==100 || tag==106 {pond.set(!pond.enabled)}
        else if tag==101 || tag==102 {pond.resize(pond.count+(tag==101 ? -1:1))}
        else if tag==103 || tag==104 {pond.walk(tag==104)}
        else if tag==105 {pond.feed()}
        else if tag==98 {
            let on=family.allHidden
            pond.set(on)
            family.setVisible(on ? 7:0);family.flock.set(on)
        } else if tag==83 || tag==87 {family.flock.set(!family.flock.enabled)}
        else if (84...86).contains(tag) {family.flock.command(tag-84)}
        else if tag==88 || tag==89 {family.flock.resize(family.flock.birds.count+(tag==88 ? -1:1))}
        else if tag==94 || tag==95 {family.pets[family.mode==3 ? 0:family.mode].resizePet(tag==94 ? -12:12)}
        else if (80...82).contains(tag) {family.setVisible(family.visible ^ (1 << (tag-80)))}
        else if tag==99 {
            fullMenu().popUp(positioning:nil,at:NSPoint(x:0,y:0),in:sender)
        } else if tag>=90 {
            if tag==93 {
                pond.feed()
                for pet in family.pets where family.enabled(pet.species) {pet.feed()}
            } else if tag==90 {family.start(manual:true)}
            else {family.social(tag==91 ? .tag:.nap,manual:true)}
        } else {
            let p=family.pets[tag/10]
            if !family.enabled(p.species) {family.setVisible(family.visible | (1<<p.species))}
            else {
                switch tag%10 {
                case 0: p.petMe()
                case 1: p.feed()
                case 2:
                    if p.tuckedIn {p.resetAction()}
                    else {
                        let sleep=NSMenuItem()
                        sleep.tag=PetView.Action.sleep.rawValue
                        p.performAction(sleep)
                    }
                default:p.menu=p.makeMenu(status:false);p.menu?.popUp(positioning:nil,at:NSPoint(x:0,y:0),in:sender)
                }
            }
        }
        refresh()
    }
}
