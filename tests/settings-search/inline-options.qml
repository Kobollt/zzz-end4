import QtQuick
import Quickshell
import qs.modules.ii.settings as S
import qs.modules.common
ShellRoot {
  FloatingWindow {
    visible: true; width: 1180; height: 780
    S.SettingsContent { id: content; anchors.fill: parent; presented: true; pageActivated: true }
    Timer {
      id: testTimer; interval: 800; repeat: true; running: true
      property int stage: 0
      property int ticks: 0
      property var field: null
      function find(item, predicate) { if (predicate(item)) return item; for (const c of item.children ?? []) { const f=find(c,predicate); if(f)return f }; return null }
      onTriggered: {
        ticks++
        if(ticks>24){console.log("QA_TIMEOUT",stage,Config.ready,content.activePageLoader?.status);Qt.quit();return}
        if(stage===0){
          if (!Config.ready || !content.activePageLoader?.item) return
          field=find(content, item=>typeof item.clearSearch === "function" && item.matches!==undefined)
          if(!field)return
          console.log("QA_INITIAL",content.currentPage,field.catalog.length);field.text="Frame";stage++
        }else if(stage===1){
          if (!content.activePageLoader?.item || content.pendingPage!==-1) return
          const item=content.activePageLoader.item;const frame=find(item, i=>i.buttonText==="Frame" && i.visible)
          console.log("QA_FRAME",content.currentPage,field.matches.length,field.currentMatch?.name,!!frame,item.searchBindings.length)
          if(!frame || field.matches.length===0 || !item.searchBindings.length){console.log("QA_FAIL_FRAME");Qt.quit();return}
          const barIndex=field.matches.findIndex(row=>row.page===2 && row.name==="Frame")
          if(barIndex<0){console.log("QA_FAIL_BAR_INDEX");Qt.quit();return}
          field.choose(barIndex);stage++
        }else if(stage===2){
          if (!content.activePageLoader?.item || content.pendingPage!==-1) return
          const item=content.activePageLoader.item;const frame=find(item, i=>i.buttonText==="Frame" && i.visible)
          console.log("QA_BAR_FRAME",content.currentPage,field.currentMatch?.name,!!frame,item.searchBindings.length)
          if(content.currentPage!==2 || !frame || !item.searchBindings.length){console.log("QA_FAIL_BAR_FRAME");Qt.quit();return}
          field.text="bar layout battery";stage++
        }else if(stage===3){
          if (!content.activePageLoader?.item || content.pendingPage!==-1) return
          const item=content.activePageLoader.item;const match=field.currentMatch
          const group=find(item,i=>i.searchSection===true&&i.title==="Bar layout"&&i.visible)
          console.log("QA_BAR_WIDGET_SEARCH",match?.name,match?.group,!!group,item.searchBindings.length)
          if(content.currentPage!==2||!group||match?.group!=="Bar layout"||!item.searchBindings.length){console.log("QA_FAIL_BAR_WIDGET_SEARCH");Qt.quit();return}
          field.text="clock enable";stage++
        }else if(stage===4){
          if (!content.activePageLoader?.item || content.pendingPage!==-1) return
          const item=content.activePageLoader.item;const match=field.currentMatch
          console.log("QA_CLOCK",content.currentPage,match?.name,match?.group,item.searchBindings.length)
          if(!match || !item.searchBindings.length){console.log("QA_FAIL_CLOCK");Qt.quit();return}
          field.text="___nonexistent___";stage++
        }else if(stage===5){
          console.log("QA_EMPTY",content.emptySearch,content.activePageLoader.visible);if(!content.emptySearch || content.activePageLoader.visible){console.log("QA_FAIL_EMPTY");Qt.quit();return}
          field.clearSearch();stage++
        }else if(stage===6){
          console.log("QA_CLEAR",content.searchingSettings,content.activePageLoader?.visible,content.activePageLoader?.item?.searchBindings.length)
          if(content.searchingSettings || !content.activePageLoader?.visible || content.activePageLoader?.item?.searchBindings.length){console.log("QA_FAIL_CLEAR");Qt.quit();return}
          console.log("QA_PASS_REAL_OPTIONS");Qt.quit()
        }
      }
    }
  }
}
