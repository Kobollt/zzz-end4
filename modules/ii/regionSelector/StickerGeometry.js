.pragma library
function clamp(value, lo, hi) { return Math.min(Math.max(value,lo),Math.max(lo,hi)); }
function intersects(a,b) { return a.w>0&&a.h>0&&b.w>0&&b.h>0&&a.x < b.x+b.w && a.x+a.w > b.x && a.y < b.y+b.h && a.y+a.h > b.y; }
// Match the actual selector crop clamping and raster renderer rounding.
function selectionRect(v,w,h) {
    const x=clamp(v.x,0,w-v.w),y=clamp(v.y,0,h-v.h);
    return {x:x,y:y,w:clamp(v.w,0,w-x),h:clamp(v.h,0,h-y)};
}
function physicalSize(v,w,h,sourceW,sourceH) {
    const sx=sourceW/w,sy=sourceH/h;
    return {w:clamp(Math.round((v.x+v.w)*sx),0,sourceW)-clamp(Math.round(v.x*sx),0,sourceW),h:clamp(Math.round((v.y+v.h)*sy),0,sourceH)-clamp(Math.round(v.y*sy),0,sourceH)};
}
function dimensionBadge(v,w,h,bw=129,bh=24) {
    bw=Math.min(bw,w-6);bh=Math.min(bh,h-6);
    return {x:clamp(v.x+(v.w-bw)/2,3,w-bw-3),y:clamp(v.y>=bh+8?v.y-bh-5:v.y+5,3,h-bh-3),w:bw,h:bh};
}
// Starting rectangle and pointer deltas are in immutable output coordinates.
function reshape(v,mode,dx,dy,w,h,minSize=8) {
    const mw=Math.min(minSize,w),mh=Math.min(minSize,h);
    if(mode==="move")return {x:clamp(v.x+dx,0,w-v.w),y:clamp(v.y+dy,0,h-v.h),w:v.w,h:v.h};
    let l=v.x,t=v.y,r=v.x+v.w,b=v.y+v.h;
    if(mode.includes("w"))l=clamp(l+dx,0,r-mw);
    if(mode.includes("e"))r=clamp(r+dx,l+mw,w);
    if(mode.includes("n"))t=clamp(t+dy,0,b-mh);
    if(mode.includes("s"))b=clamp(b+dy,t+mh,h);
    return {x:l,y:t,w:r-l,h:b-t};
}
// Match Native region_layout.hpp; all dimensions are logical, never crop pixels.
function layout(width,height,v,actionWidth,actionHeight,railWidth,badgeWidth,badgeHeight) {
    const gap=8,edge=4;
    function screen(r,pad=edge){const w=Math.min(r.w,Math.max(0,width-2*pad)),h=Math.min(r.h,Math.max(0,height-2*pad));return {x:clamp(r.x,pad,width-pad-w),y:clamp(r.y,pad,height-pad-h),w:w,h:h};}
    const full=v.x<=4&&v.y<=4&&v.x+v.w>=width-4&&v.y+v.h>=height-4;
    const aw=Math.min(actionWidth,width-2*edge),ah=Math.min(actionHeight,height-2*edge),bottom=v.y+v.h,cx=clamp(v.x+(v.w-aw)/2,edge,width-edge-aw);
    let action;
    if(full)action=screen({x:cx,y:bottom-ah-gap,w:aw,h:ah});
    else if(bottom+gap+ah<=height-edge)action={x:cx,y:bottom+gap,w:aw,h:ah};
    else if(v.y-gap-ah>=edge)action={x:cx,y:v.y-gap-ah,w:aw,h:ah};
    else if(v.x+v.w+gap+aw<=width-edge)action=screen({x:v.x+v.w+gap,y:v.y+(v.h-ah)/2,w:aw,h:ah});
    else if(v.x-gap-aw>=edge)action=screen({x:v.x-gap-aw,y:v.y+(v.h-ah)/2,w:aw,h:ah});
    else action=screen({x:cx,y:bottom-ah-gap,w:aw,h:ah});
    let badge=dimensionBadge(v,width,height,badgeWidth,badgeHeight);
    if(intersects(badge,action)){const old=badge;badge={x:0,y:0,w:0,h:0};for(let y of [v.y+5,action.y-old.h-5,action.y+action.h+5,height-old.h-edge]){const r=screen({x:old.x,y:y,w:old.w,h:old.h});if(!intersects(r,action)){badge=r;break;}}}
    let item=Math.max(12,Math.min(clamp(Math.floor((v.h-6)/9),21,36),Math.floor((height-2*edge-6)/9)));
    let rh=item*9+6,aligned=v.y+(v.h>=rh?v.h-rh:0),rail=null;
    const xs=[v.x+v.w+gap,v.x-gap-railWidth,v.x+v.w-railWidth-gap,v.x+gap,width-edge-railWidth,edge];
    for(let n=item;n>=12&&!rail;n--){const hh=9*n+6;
        for(let k=0;k<xs.length&&!rail;k++){
            const x=xs[k];if(k<2&&(x<edge||x+railWidth>width-edge))continue;if(k>=2&&k<4&&v.w<railWidth+gap*2)continue;
            for(let y of [aligned,v.y,action.y-hh-gap,action.y+action.h+gap]){
                let r=screen({x:x,y:y,w:railWidth,h:hh});if(r.h!==hh||intersects(r,action)||intersects(r,badge)||(k<2&&intersects(r,v)))continue;
                rail=Object.assign(r,{cell:n,horizontal:false});break;
            }
        }
    }
    if(!rail){const n=Math.min(28,Math.max(12,Math.floor((width-2*edge-6)/9))),rw=Math.min(width-2*edge,9*n+6),hh=Math.min(38,height-2*edge),xx=v.x+(v.w-rw)/2;
        const ys=[v.y+5,action.y+action.h+gap,action.y-hh-gap,height-hh-edge,edge,bottom-hh];
        for(let y of ys){let r=screen({x:xx,y:y,w:rw,h:hh});if(!intersects(r,action)&&!intersects(r,badge)){rail=r;break;}}
        if(!rail)for(let y of ys){let r=screen({x:xx,y:y,w:rw,h:hh});if(!intersects(r,action)){rail=r;break;}}
        if(!rail)rail=screen({x:xx,y:edge,w:rw,h:hh});
        if(intersects(rail,badge)){for(let y of [rail.y+rail.h+5,rail.y-badge.h-5,height-badge.h-edge,edge]){let r=screen({x:badge.x,y:y,w:badge.w,h:badge.h});if(!intersects(r,rail)&&!intersects(r,action)){badge=r;break;}}if(intersects(rail,badge))badge={x:0,y:0,w:0,h:0};}
        rail.cell=Math.max(1,Math.floor((rail.w-6)/9));rail.horizontal=true;
    }
    return {rail:rail,actions:action,badge:badge,full:full};
}
