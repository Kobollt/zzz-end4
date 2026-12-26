import QtQuick
import QtTest
import "../../modules/ii/dock" as Dock

Item {
    id: scene
    width: 900; height: 600
    Dock.DockOverlayMotion { id: motion; variant: "options" }
    Dock.DockOverlayAccent { id: cue; anchors.fill: parent; motion: motion }
    Loader {
        id: lifetime
        active: motion.mounted
        sourceComponent: Item { property int marker: 19 }
    }
    SignalSpy { id: changes; target: motion; signalName: "progressChanged" }

    TestCase {
        name: "DockOverlayMotion"
        when: windowShown
        function init() {
            motion.reducedMotion = true
            motion.requested = false
            motion.suspended = false
            motion.ready = true
            motion.variant = "options"
            motion.reducedMotion = false
            changes.clear()
        }
        function test_variants_data() {
            return [{tag:"options",dx:0,dy:8,scale:1.065}, {tag:"more",dx:9,dy:0,scale:1.035},
                {tag:"storage",dx:-12,dy:0,scale:1.018}, {tag:"wallpapers",dx:0,dy:-10,scale:1.045}]
        }
        function test_variants(data) {
            motion.variant = data.tag
            compare(motion.progress,0); compare(motion.mounted,false)
            fuzzyCompare(motion.offsetX,data.dx,0.01); fuzzyCompare(motion.offsetY,data.dy,0.01); fuzzyCompare(motion.surfaceScale,data.scale,0.001)
            motion.ready = false
            motion.requested = true
            compare(motion.mounted,true); compare(motion.progress,0); compare(motion.running,false); compare(motion.interactive,false)
            motion.ready = true
            compare(motion.running,true); compare(motion.interactive,true)
            compare(motion.enterDuration,610); compare(motion.exitDuration,440)
            wait(305); verify(motion.progress>0 && motion.progress<1); verify(cue.visible); verify(cue.coverage>=Math.min(cue.width,cue.height))
            tryCompare(motion,"running",false,800)
            fuzzyCompare(motion.progress,1,0.0001); compare(motion.mounted,true)
            fuzzyCompare(motion.offsetX,0,0.001); fuzzyCompare(motion.offsetY,0,0.001); fuzzyCompare(motion.surfaceScale,1,0.001); fuzzyCompare(motion.surfaceOpacity,1,0.001); compare(cue.visible,false)
            const item=lifetime.item; verify(item && item.marker===19)
            changes.clear(); wait(140); compare(changes.count,0)
            motion.requested=false
            compare(motion.interactive,false); compare(motion.mounted,true); compare(lifetime.item,item)
            wait(Math.round(motion.exitDuration * 0.55)); verify(motion.progress>0 && motion.progress<1); verify(cue.visible)
            tryCompare(motion,"mounted",false,800); compare(lifetime.item,null); compare(motion.progress,0); compare(cue.visible,false)
            changes.clear(); wait(100); compare(changes.count,0)
        }
        function test_phase_geometry_is_continuous() {
            for (const kind of ["options", "more", "storage", "wallpapers"]) {
                motion.variant = kind
                motion.progress = 0
                let previous = [0, motion.offsetX, motion.offsetY, motion.surfaceScale]
                for (let i=1;i<=100;++i) {
                    motion.progress = i/100
                    const current = [motion.surfaceOpacity, motion.offsetX, motion.offsetY, motion.surfaceScale]
                    compare(current[0], i < 50 ? 0 : 1)
                    verify(Math.abs(current[1]-previous[1]) <= 0.36)
                    verify(Math.abs(current[2]-previous[2]) <= 0.30)
                    verify(Math.abs(current[3]-previous[3]) <= 0.0019)
                    verify(motion.edgeOpacity >= 0 && motion.edgeOpacity <= 1)
                    previous = current
                }
                motion.progress = 0
            }
        }
        function test_midpoint_opaque_shutter_covers_stage() {
            for (const kind of ["options", "more", "storage", "wallpapers"]) {
                motion.variant = kind
                for (const phase of [.49,.5,.51]) {
                    motion.progress = phase
                    wait(40)
                    compare(motion.surfaceOpacity,phase >= .5 ? 1 : 0)
                    verify(cue.visible)
                    const rendered = grabImage(cue)
                    for (const x of [2, Math.floor(cue.width/2), Math.floor(cue.width)-3])
                        for (const y of [2, Math.floor(cue.height/2), Math.floor(cue.height)-3])
                            compare(rendered.pixel(x,y), "#101012")
                }
            }
            motion.progress = 0
        }
        function test_reverse_without_jump_or_reload() {
            motion.requested=true; wait(235)
            const mid=motion.progress; const loaded=lifetime.item
            motion.requested=false; fuzzyCompare(motion.progress,mid,0.02); compare(lifetime.item,loaded)
            wait(55); const closing=motion.progress; verify(closing<mid)
            motion.requested=true; fuzzyCompare(motion.progress,closing,0.02); compare(lifetime.item,loaded)
            tryCompare(motion,"running",false,800); compare(motion.progress,1); compare(lifetime.item,loaded)
        }
        function test_cancel_before_async_ready() {
            motion.ready=false; motion.requested=true; compare(motion.mounted,true)
            motion.requested=false; compare(motion.mounted,false); compare(lifetime.item,null)
            motion.ready=true; compare(motion.progress,0); compare(motion.running,false)
        }
        function test_lock_resume_no_animation_data() { return [{tag:"options"},{tag:"more"},{tag:"storage"},{tag:"wallpapers"}] }
        function test_lock_resume_no_animation(data) {
            motion.variant=data.tag
            motion.reducedMotion=true; motion.requested=true; motion.reducedMotion=false
            const item=lifetime.item; verify(item); item.marker=42
            changes.clear()
            for (let i=0;i<3;i++) {
                motion.suspended=true
                compare(motion.interactive,false);compare(motion.mounted,true);compare(motion.progress,1)
                compare(lifetime.item,item);compare(cue.visible,false)
                motion.suspended=false
                compare(motion.interactive,true);compare(motion.running,false);compare(motion.progress,1)
                compare(lifetime.item,item);compare(item.marker,42)
            }
            wait(120);compare(changes.count,0)
        }
        function test_lock_during_open_or_pending_ready() {
            motion.requested=true;wait(90);verify(motion.running)
            const item=lifetime.item
            motion.suspended=true;compare(motion.progress,1);compare(motion.running,false)
            motion.suspended=false;compare(motion.progress,1);compare(lifetime.item,item);compare(cue.visible,false)
            motion.reducedMotion=true;motion.requested=false;motion.reducedMotion=false
            motion.ready=false;motion.requested=true
            const pending=lifetime.item
            motion.suspended=true;motion.suspended=false;compare(motion.progress,0);verify(!motion.running)
            motion.ready=true;compare(motion.progress,1);compare(lifetime.item,pending);verify(!motion.running)
            motion.suspended=true;motion.requested=false;compare(motion.mounted,false);compare(lifetime.item,null)
            motion.suspended=false;motion.requested=true;verify(motion.running)
        }
        function test_reduce_motion_midflight() {
            motion.requested=true; wait(75); verify(motion.running)
            motion.reducedMotion=true; compare(motion.running,false); compare(motion.progress,1); compare(cue.visible,false)
            motion.requested=false; compare(motion.progress,0); compare(motion.mounted,false); compare(motion.running,false)
            motion.requested=true; compare(motion.progress,1); compare(motion.running,false)
        }
    }
}
