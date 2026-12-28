pragma Singleton

import QtQuick
import Quickshell

// Keep cold thumbnail decoding from starting one ImageMagick process per
// visible tile. Recycled/destroyed delegates release their request.
Singleton {
    id: root
    readonly property int concurrency: 2
    property var queued: []
    property var running: []
    function request(owner, start, priority) {
        if (running.includes(owner) || queued.some(job => job.owner === owner)) return
        queued = queued.concat([{owner: owner, start: start, priority: priority}])
        Qt.callLater(drain)
    }
    function release(owner) {
        queued = queued.filter(job => job.owner !== owner)
        running = running.filter(item => item !== owner)
        Qt.callLater(drain)
    }
    function drain() {
        while (running.length < concurrency && queued.length > 0) {
            // Priority is read lazily because ring slots can scroll/recycle
            // while queued. FIFO among equally visible tiles.
            let index = 0
            for (let i=1; i<queued.length; i++) {
                if (queued[i].owner && queued[i].priority() > (queued[index].owner ? queued[index].priority() : -1))
                    index = i
            }
            const job = queued[index]
            const remaining = queued.slice()
            remaining.splice(index, 1)
            queued = remaining
            if (!job.owner) continue
            running = running.concat([job.owner])
            if (!job.start()) running = running.filter(item => item !== job.owner)
        }
    }
}
