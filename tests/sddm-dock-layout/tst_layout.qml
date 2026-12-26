import QtQuick
import QtTest
import QtQml.Models
import "theme" as Theme
Item {
 id: scene
 width: 1920; height: 1080
 property var config: ({ Background: "Backgrounds/background.png", HideSystemButtons: "false" })
 property var keyboard: ({ layouts: [{shortName: "us"}, {shortName: "ru"}], currentLayout: 0 })
 QtObject {
   id: sddm
   property bool canPowerOff: true; property bool canReboot: true
   signal loginFailed()
   function login(u,p,s) { throw new Error("must never authenticate") }
   function powerOff() { throw new Error("must never power off") }
   function reboot() { throw new Error("must never reboot") }
 }
 ListModel {
   id: userModel
   property int lastIndex: 0
   property string lastUser: "Tester"
   function rowCount() { return count }
   function index(i, col) { return i }
   function data(i, role) { return get(i).name }
   ListElement { name: "Tester"; realName: "Tester" }
   ListElement { name: "Other Tester"; realName: "Other Tester" }
 }
 ListModel {
   id: sessionModel
   property int lastIndex: 0
   function rowCount() { return count }
   function index(i, col) { return i }
   function data(i, role) { return get(i).name }
   ListElement { name: "Hyprland" }
   ListElement { name: "Plasma Wayland" }
   ListElement { name: "Niri" }
 }
 Theme.Main { id: subject; anchors.fill: parent }
 TestCase {
   name: "SddmDockLayout"; when: windowShown
   function test_layout_data() { return [{tag:"1920x1080",w:1920,h:1080},{tag:"1366x768",w:1366,h:768},{tag:"800x600",w:800,h:600},{tag:"320x480",w:320,h:480},{tag:"1600x500",w:1600,h:500}] }
   function test_layout(d) {
     scene.width=d.w; scene.height=d.h
     subject.introScreen=true; subject.reveal=0; subject.tvTransition=false; subject.currentSessionIndex=0; subject.currentUserIndex=0; subject.wmMenuOpen=false; subject.userMenuOpen=false
     wait(100)
     var dock=findChild(subject,"sddmSessionBar"), user=findChild(subject,"sddmUserSelector"), users=findChild(subject,"sddmUserMenu"), sess=findChild(dock,"accessSessionButton"), menu=findChild(subject,"sddmSessionMenu")
     verify(dock && user && users && sess && menu)
     verify(user.mapToItem(subject,0,user.height).y < dock.y,"user below dock")
     verify(sess.visible && sess.mapToItem(subject, sess.width,0).x <= d.w,"session control absent")
     mouseClick(user,user.width/2,user.height/2)
     tryCompare(subject,"userMenuOpen",true)
     verify(users.mapToItem(subject,0,users.height).y < dock.y,"user popup intersects dock")
     tryVerify(function(){return findChild(users,"sddmUserChoice1") !== null})
     wait(200)
     var userChoice=findChild(users,"sddmUserChoice1")
     mouseClick(userChoice,userChoice.width/2,userChoice.height/2)
     tryCompare(subject,"currentUserIndex",1)
     compare(subject.getCurrentUserName(),"Other Tester")
     mouseClick(user,user.width/2,user.height/2)
     tryCompare(subject,"userMenuOpen",true)
     mouseClick(sess,sess.width/2,sess.height/2)
     tryCompare(subject,"wmMenuOpen",true); compare(subject.userMenuOpen,false)
     verify(menu.y+menu.height < dock.y,"session menu intersects dock")
     tryVerify(function(){return findChild(menu,"sddmSessionChoice1") !== null})
     var option=findChild(menu,"sddmSessionChoice1"); mouseClick(option,option.width/2,option.height/2)
     tryCompare(subject,"currentSessionIndex",1); compare(subject.wmMenuOpen,false)
     compare(dock.sessionName,"Plasma Wayland")
     subject.introScreen=false; subject.reveal=1
     wait(100)
     verify(sess.visible && dock.showLanguage)
     mouseClick(sess,sess.width/2,sess.height/2)
     tryCompare(subject,"wmMenuOpen",true)
     option=findChild(menu,"sddmSessionChoice2"); verify(option!==null); mouseClick(option,option.width/2,option.height/2)
     tryCompare(subject,"currentSessionIndex",2); compare(subject.wmMenuOpen,false)
     compare(dock.sessionName,"Niri")
   }
 }
}
