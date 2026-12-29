import QtQuick
import QtTest
import "../../qml/components" as UI
Item {
    width:500;height:260
    UI.CapsuleProgress {id:progress;width:460;radius:42;from:0;to:100;value:0}
    QtObject {
        id:fakeCtrl
        property real position:20
        property real lastSeek:-1
        property int seekCount:0
        function command(name,val){if(name==="seek"){lastSeek=val;seekCount++;position=val}}
    }
    UI.CapsuleProgress {
        id:boundProgress;y:80;width:460;radius:42;from:0;to:100
        property real pendingSeekValue:0
        property bool seekActive:false
        Binding on value {
            when:!boundProgress.pressed&&!boundProgress.seekActive
            value:fakeCtrl.position
            restoreMode:Binding.RestoreNone
        }
        onPressedChanged:{
            if(pressed){seekActive=true;pendingSeekValue=value}
            else if(seekActive){const target=pendingSeekValue;fakeCtrl.command("seek",target);seekActive=false}
        }
        onMoved:{if(pressed)pendingSeekValue=value;else fakeCtrl.command("seek",value)}
    }
    UI.GlassMaterial {
        id:glass;y:180;width:120;height:40;dark:true;glassEnabled:false
        configuration:({glassTone:"auto"})
    }
    UI.DesignTokens { id:toneTokens; light:false; glassTone:"auto" }
    UI.GlassToggle { id:toneToggle; y:228; tokens:toneTokens; compact:true }
    UI.GlassField { id:toneField; x:80; y:228; width:160; tokens:toneTokens; translucent:true }
    TestCase {
        name:"CapsuleProgress";when:windowShown
        function test_wide_hit_target_keeps_native_slider_input(){
            mouseClick(progress,progress.width/2,16,Qt.LeftButton)
            verify(progress.value>45&&progress.value<55,"16 px below the visible stroke must remain clickable")
            const previous=progress.value
            mouseClick(progress,progress.width*.8,38,Qt.LeftButton)
            compare(progress.value,previous,"Distant Dock content must not seek")
            progress.forceActiveFocus();keyClick(Qt.Key_Right);verify(progress.value>previous)
        }
        function test_bound_progress_click_and_drag_do_not_snap_back(){
            fakeCtrl.position=20;fakeCtrl.lastSeek=-1;fakeCtrl.seekCount=0
            mousePress(boundProgress,boundProgress.width*0.75,16,Qt.LeftButton)
            verify(boundProgress.seekActive)
            // Simulated stale tick while dragging must not overwrite slider value
            fakeCtrl.position=21
            verify(boundProgress.value>65,"Slider must stay at drag position during stale backend ticks")
            mouseRelease(boundProgress,boundProgress.width*0.75,16,Qt.LeftButton)
            compare(fakeCtrl.seekCount,1)
            verify(fakeCtrl.lastSeek>65&&fakeCtrl.lastSeek<85,"Release must seek to clicked target")
            verify(!boundProgress.seekActive)
            verify(boundProgress.value>65,"Slider must not snap back to stale position after release")
        }
        function test_glass_material_tone_override(){
            compare(glass.effectiveDark,true)
            compare(glass.toneOverridden,false)
            glass.configuration=({glassTone:"light"})
            compare(glass.effectiveDark,false)
            compare(glass.toneOverridden,true)
            compare(glass.effectiveBackdropColor.toString(),"#f5f6fa")
            compare(glass.effectiveFallbackColor.toString(),"#edf0f7")
            glass.dark=false
            glass.configuration=({glassTone:"dark"})
            compare(glass.effectiveDark,true)
            compare(glass.toneOverridden,true)
            compare(glass.effectiveBackdropColor.toString(),"#10121b")
            glass.configuration=({glassTone:"auto"})
            compare(glass.effectiveDark,false)
            compare(glass.toneOverridden,false)
        }
        function test_design_tokens_glass_tone_overrides_controls(){
            compare(toneTokens.light,false)
            compare(toneTokens.glassLight,false)
            compare(toneTokens.toneOverridden,false)
            const baseSurface=toneTokens.controlSurface.toString()
            const baseField=toneTokens.controlFieldFill.toString()
            const baseFrosted=toneTokens.controlFrostedFill.toString()
            const baseBorder=toneTokens.controlBorder.toString()
            const baseThumb=toneTokens.controlThumb.toString()
            const baseText=toneTokens.text.toString()
            toneTokens.glassTone="light"
            compare(toneTokens.light,false)
            compare(toneTokens.text.toString(),baseText)
            compare(toneTokens.glassLight,true)
            compare(toneTokens.toneOverridden,true)
            verify(toneTokens.controlSurface.toString()!==baseSurface,"Toggle track surface must switch to light glass")
            verify(toneTokens.controlFieldFill.toString()!==baseField,"Input/dropdown fill must switch to light glass")
            verify(toneTokens.controlFrostedFill.toString()!==baseFrosted,"Frosted button fill must switch to light glass")
            verify(toneTokens.controlBorder.toString()!==baseBorder,"Control border must switch to light glass")
            verify(toneTokens.controlThumb.toString()!==baseThumb,"Toggle thumb must switch to light glass")
            verify(toneToggle.indicator!==null&&toneField.background!==null)
            toneTokens.glassTone="auto"
            compare(toneTokens.toneOverridden,false)
            compare(toneTokens.controlSurface.toString(),baseSurface)
        }
    }
}
