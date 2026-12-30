.pragma library
function clamp(value, lo, hi) { return Math.min(Math.max(value,lo),Math.max(lo,hi)); }
function intersects(a,b) { return a.x < b.x+b.w && a.x+a.w > b.x && a.y < b.y+b.h && a.y+a.h > b.y; }
function layout(width,height,v,actionWidth,actionHeight,railWidth,badgeWidth,badgeHeight) {
    const gap=8,edge=4;
    actionWidth=Math.min(actionWidth,Math.max(1,width-2*edge)); actionHeight=Math.min(actionHeight,Math.max(1,height-2*edge));
    railWidth=Math.min(railWidth,Math.max(1,width-2*edge));
    const cell=Math.max(8,Math.min(36,Math.floor((height-2*edge-8)/8))),railHeight=8*cell+8;
    const full=v.x<=1&&v.y<=1&&v.x+v.w>=width-1&&v.y+v.h>=height-1;
    let rx=width-v.x-v.w>=railWidth+gap+edge?v.x+v.w+gap:v.x>=railWidth+gap+edge?v.x-gap-railWidth:v.x+v.w-railWidth-gap;
    const rail={x:clamp(rx,edge,width-railWidth-edge),y:clamp(v.y+v.h-railHeight,edge,height-railHeight-edge),w:railWidth,h:railHeight,cell:cell};
    const cx=clamp(v.x+v.w/2-actionWidth/2,edge,width-actionWidth-edge);
    const below=v.y+v.h+gap,above=v.y-gap-actionHeight,inside=v.y+v.h-gap-actionHeight;
    const fits=y=>y>=edge&&y+actionHeight<=height-edge;
    let candidates=full?[inside]:[below,above,inside];
    let actions=null;
    for(let i=0;i<candidates.length;i++) {
        let y=candidates[i];if(!fits(y))continue;
        let a={x:cx,y:y,w:actionWidth,h:actionHeight};
        if(!intersects(a,rail)){actions=a;break;}
        // If centred space is blocked by the rail, keep the same vertical
        // priority and try free horizontal space next to it.
        if(!full)for(let x of [rail.x-actionWidth-gap,rail.x+rail.w+gap]){
            if(x<edge||x+actionWidth>width-edge)continue;
            a={x:x,y:y,w:actionWidth,h:actionHeight};if(!intersects(a,rail)){actions=a;break;}
        }
        if(actions)break;
    }
    if(!actions)actions={x:cx,y:clamp(inside,edge,height-actionHeight-edge),w:actionWidth,h:actionHeight};
    badgeWidth=Math.min(badgeWidth,Math.max(1,width-2*edge));
    const badge={x:clamp(v.x+v.w/2-badgeWidth/2,edge,width-badgeWidth-edge),y:clamp(v.y>=badgeHeight+gap+edge?v.y-gap-badgeHeight:v.y+gap,edge,height-badgeHeight-edge),w:badgeWidth,h:badgeHeight};
    return {rail:rail,actions:actions,badge:badge,full:full};
}
