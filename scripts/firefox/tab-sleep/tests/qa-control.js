"use strict";
// Test-copy-only bootstrap, never included in the distributable archive.
// Advance extension policy time without changing host or browser clocks.
const qaRealNow = Date.now.bind(Date);
let qaOffset = 0;
Date.now = () => qaRealNow() + qaOffset;
browser.runtime.onMessage.addListener((message,sender) => {
  if(message?.namespace !== "zzz-tab-sleep-qa" || sender.id !== browser.runtime.id) return;
  return (async()=>{
    switch(message.op){
      case "advance": qaOffset += message.minutes * 60_000; return message.alarm
        ? (browser.alarms.create(TabSleep.ALARM,{delayInMinutes:.02}),true)
        : engine.scan();
      case "protect": return engine.protect(message.id,message.value);
      case "status": return engine.current();
      default: throw Error("unknown QA operation");
    }
  })();
});
