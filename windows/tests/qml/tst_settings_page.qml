import QtQuick
import QtQuick.Controls
import QtTest
import "../../qml/settings"

Item {
    width: 780; height: 720
    Rectangle { anchors.fill: parent; color: "#10121b" }
    QtObject {
        id: controller
        property var appearancePresets:[{name:"balanced",label:"Balanced",builtIn:true}]
        function saveAppearancePreset(name){appearancePresets=appearancePresets.concat([{name:name,builtIn:false}]);revision++;return true}
        function applyAppearancePreset(name){lastAppliedPreset=name}
        function renameAppearancePreset(oldName,newName){appearancePresets=appearancePresets.map(function(row){return row.name===oldName?{name:newName,builtIn:false}:row});revision++}
        function deleteAppearancePreset(name){appearancePresets=appearancePresets.filter(function(row){return row.name!==name});revision++}
        property var lyricPresets:[{name:"soft",label:"Soft",builtIn:true}]
        property string lastAppliedPreset:""
        function saveLyricPreset(name){lyricPresets=lyricPresets.concat([{name:name,builtIn:false}]);revision++}
        function applyLyricPreset(name){lastAppliedPreset=name}
        function renameLyricPreset(oldName,newName){lyricPresets=lyricPresets.map(function(row){return row.name===oldName?{name:newName,builtIn:false}:row});revision++}
        function deleteLyricPreset(name){lyricPresets=lyricPresets.filter(function(row){return row.name!==name});revision++}
        property int revision: 0
        property bool restartPending:false
        property int restartClicks:0
        function restartApplication(){restartClicks++}
        property var values: ({motion:true})
        property var appearance: ({glassMotion:true,glassBlur:2.4,glassDispersion:.07})
        property bool inherit: true
        property var settingsCatalog: [
            {key:"motion",label:"TEST animations",group:0,section:0,type:"bool",defaultValue:true},
            {key:"language",label:"TEST language",group:0,section:0,type:"enum",defaultValue:"en",options:[{label:"English",value:"en"},{label:"简体中文",value:"zh_CN"}]},
            {key:"shortcut",label:"TEST shortcut",group:0,section:0,type:"shortcut",defaultValue:""},
            {key:"testColor",label:"TEST color",group:0,section:0,type:"color",defaultValue:"auto"},
            {key:"lyrics/offset",label:"TEST sync offset",group:3,section:4,type:"int",defaultValue:0,min:-10000,max:10000,step:100,advanced:true},
            {key:"lyrics/testScroll",label:"TEST scroll effect",group:3,section:4,type:"bool",defaultValue:false,advanced:true,subgroup:"scroll"}
        ]
        property var appearanceDescriptors: [
            {key:"glassMotion",label:"TEST optical motion",group:"glass",type:"bool",defaultValue:true},
            {key:"glassBlur",label:"TEST blur",group:"glass",type:"real",defaultValue:2.4,min:0,max:20,step:.2},
            {key:"glassDispersion",label:"TEST dispersion",group:"glass",type:"real",defaultValue:.07,min:0,max:.3,step:.01,advanced:true}
        ]
        property var devices: []
        property string status: "Disconnected"
        property bool online: false
        property string lyricProvider: "lrclib"
        property string lastProviderTest: ""
        property string coverSource:"Phone artwork · 363×363"
        property string lastCoverTest:""
        property var coverProviders:[
            {id:"netease",name:"NetEase COVER TEST",status:"available",enabled:true,enabledKey:"cover/providers/netease/enabled",width:1400,height:1400,elapsedMs:550},
            {id:"qq",name:"QQ COVER TEST",status:"empty",enabled:true,enabledKey:"cover/providers/qq/enabled"},
            {id:"musicbrainz",name:"CAA COVER TEST",status:"unknown",enabled:true,enabledKey:"cover/providers/musicbrainz/enabled"}
        ]
        function testCoverProvider(id){lastCoverTest=id}
        property var lyricProviders: [
            {id:"lrclib",name:"LRCLIB TEST",capabilities:["search","line"],status:"unknown",enabled:true,enabledKey:"lyrics/providers/lrclib/enabled"},
            {id:"netease",name:"NetEase TEST",capabilities:["line","word","translation"],status:"available",enabled:true,enabledKey:"lyrics/providers/netease/enabled"}
        ]
        function setting(key,fallback){return values[key]===undefined?fallback:values[key]}
        function setSetting(key,value){const next=Object.assign({},values);next[key]=value;values=next;revision++}
        function appearanceConfig(scope){return appearance}
        function appearanceInherited(scope){return inherit}
        function setAppearance(scope,key,value){const next=Object.assign({},appearance);next[key]=value;appearance=next;revision++}
        function setAppearanceInherited(scope,value){inherit=value;revision++}
        function testLyricProvider(id){lastProviderTest=id}
    }
    SettingsPage {
        id: page
        anchors.fill:parent;anchors.margins:16
        controller:controller;settingsRevision:controller.revision
        iconFontSource:Qt.resolvedUrl("../../../assets/vendor/lucide/font/lucide.ttf")
        motion:false
    }
    SignalSpy { id: searchSpy; target:page; signalName:"searchDevicesRequested" }
    TestCase {
        name:"SettingsPage"
        when:windowShown
        function init(){page.navigate(0,0);controller.values={motion:true};controller.appearance={glassMotion:true,glassBlur:2.4,glassDispersion:.07};controller.inherit=true;controller.revision++;searchSpy.clear();waitForRendering(page)}
        function test_appearance_preset_dialogs_are_independent(){
            page.navigate(4,0);waitForRendering(page)
            tryVerify(function(){return findChild(page,"appearancePresetSave")!==null})
            page.editPresetName("save",true);wait(30)
            const field=findChild(page,"presetNameField");field.text="TEST appearance"
            mouseClick(findChild(page,"presetNameSave"));wait(30)
            verify(controller.appearancePresets.some(function(row){return row.name==="TEST appearance"}))
            verify(!controller.lyricPresets.some(function(row){return row.name==="TEST appearance"}))
            page.editPresetName("rename",true);wait(30);field.text="TEST renamed appearance"
            mouseClick(findChild(page,"presetNameSave"));wait(30)
            verify(controller.appearancePresets.some(function(row){return row.name==="TEST renamed appearance"}))
            const dialog=findChild(page,"presetDeleteDialog");dialog.open();wait(30)
            mouseClick(findChild(page,"presetDeleteConfirm"));wait(30)
            verify(!controller.appearancePresets.some(function(row){return row.name==="TEST renamed appearance"}))
        }
        function test_preset_dialogs_persist_rename_and_delete(){
            page.navigate(3,6);waitForRendering(page)
            page.editPresetName("save");wait(30)
            const field=findChild(page,"presetNameField");verify(field);field.text="TEST custom"
            const save=findChild(page,"presetNameSave");verify(save.enabled);mouseClick(save,save.width/2,save.height/2);wait(30)
            verify(controller.lyricPresets.some(function(row){return row.name==="TEST custom"}));compare(page.selectedPresetName,"TEST custom")
            page.editPresetName("rename");wait(30);field.text="TEST renamed";mouseClick(save,save.width/2,save.height/2);wait(30)
            verify(controller.lyricPresets.some(function(row){return row.name==="TEST renamed"}))
            const dialog=findChild(page,"presetDeleteDialog");dialog.open();wait(30)
            const confirm=findChild(page,"presetDeleteConfirm");mouseClick(confirm,confirm.width/2,confirm.height/2);wait(30)
            verify(!controller.lyricPresets.some(function(row){return row.name==="TEST renamed"}))
        }
        function test_confirmation_preserves_cancel_and_standard_buttons(){
            const dialog=findChild(page,"resetSettingsConfirm");verify(dialog)
            page.pendingReset={kind:"all"};dialog.open();tryCompare(dialog,"opened",true)
            verify(dialog.background.glassEnabled)
            verify(dialog.header.text.length>0)
            verify(dialog.footer.count>=2)
            keyClick(Qt.Key_Escape);tryCompare(dialog,"visible",false)
            compare(controller.values.motion,true)
        }
        function test_preset_buttons_respect_large_panel_radius(){
            controller.setAppearance("popup","glassRadius",48)
            page.editPresetName("save",true)
            const dialog=findChild(page,"presetNameDialog")
            tryCompare(dialog,"opened",true)
            const save=findChild(page,"presetNameSave")
            compare(dialog.panelRadius,48)
            tryVerify(function(){
                const bottomRight=save.mapToItem(dialog.footer,save.width,save.height)
                return dialog.footer.width-bottomRight.x>=dialog.footerInset-1&&
                    dialog.footer.height-bottomRight.y>=dialog.footerBottomInset-1
            })
            dialog.reject()
        }
        function test_advanced_only_subgroup_is_hidden_when_collapsed(){
            page.setAdvanced(3,4,false)
            compare(page.subgroupsFor(3,4).length,0)
            page.setAdvanced(3,4,true)
            compare(page.subgroupsFor(3,4)[0].key,"scroll")
            page.setAdvanced(3,4,false)
        }
        function test_scroll_position_survives_reopening_settings(){
            const original=controller.settingsCatalog
            const rows=Array.from({length:22},function(_,i){return {key:"scroll-test-"+i,label:"Test",group:4,section:0,type:"bool",defaultValue:false}})
            controller.settingsCatalog=original.concat(rows)
            page.navigate(4,0)
            const flick=findChild(page,"settingsScroll").contentItem
            tryVerify(function(){return flick.contentHeight>flick.height+180})
            wait(80)
            mouseWheel(flick,Math.round(flick.width*.52),Math.round(flick.height*.72),0,-120)
            tryVerify(function(){return flick.contentY>0})
            flick.cancelFlick();flick.contentY=0
            mouseDrag(flick,Math.round(flick.width*.52),Math.round(flick.height*.72),0,-110,Qt.LeftButton)
            tryVerify(function(){return flick.contentY>30})
            flick.cancelFlick()
            flick.contentY=180
            page.rememberPosition()
            page.visible=false
            flick.contentY=0
            page.visible=true
            tryCompare(flick,"contentY",180)
            compare(page.activeGroup,4)
            controller.settingsCatalog=original
        }
        function test_active_section_and_subgroup_pin_and_can_collapse(){
            const original=controller.settingsCatalog
            const rows=Array.from({length:22},function(_,i){return {
                key:"sticky-test-"+i,label:"TEST pinned row",group:3,section:2,
                subgroup:"layout",type:"bool",defaultValue:false
            }})
            controller.settingsCatalog=original.concat(rows)
            page.setSubgroupExpanded(3,2,"layout",true)
            page.navigate(3,2)
            const flick=findChild(page,"settingsScroll").contentItem
            tryVerify(function(){return flick.contentHeight>flick.height+280})
            const section=findChild(page,"section-3/2")
            const sectionHeading=findChild(section,"section-heading-3/2")
            const subgroup=findChild(section,"subgroup-3/2/layout")
            const subgroupHeading=findChild(subgroup,"subgroup-heading-3/2/layout")
            flick.contentY=page.contentTop(subgroup)+150
            tryVerify(function(){return section.pinnedOffset>0&&subgroup.pinnedOffset>0})
            fuzzyCompare(sectionHeading.mapToItem(flick,0,0).y,0,1)
            fuzzyCompare(subgroupHeading.mapToItem(flick,0,0).y,section.stickyHeaderHeight,1)
            mouseClick(subgroupHeading,30,18)
            tryVerify(function(){return page.subgroupCollapsed(3,2,"layout")})
            page.setSubgroupExpanded(3,2,"layout",true)
            wait(30)
            flick.contentY=page.contentTop(subgroup)+150
            tryVerify(function(){return section.pinnedOffset>0})
            mouseClick(sectionHeading,30,20)
            tryVerify(function(){return page.isCollapsed(3,2)})
            page.setSectionExpanded(3,2,true)
            controller.settingsCatalog=original
        }
        function test_restart_controls_appear_only_when_pending(){
            const action=findChild(page,"restartSettingsNow")
            const info=findChild(page,"restartSettingsInfo")
            verify(!action.visible&&!info.visible)
            controller.restartPending=true
            tryVerify(function(){return action.visible&&info.visible})
            mouseClick(action)
            compare(controller.restartClicks,1)
            controller.restartPending=false
            tryVerify(function(){return !action.visible&&!info.visible})
        }
        function test_switch_commits_actual_boolean(){
            const toggle=findChild(page,"editor-motion")
            verify(toggle);verify(toggle.checked)
            mouseClick(toggle,toggle.width/2,toggle.height/2)
            compare(controller.values.motion,false)
            compare(typeof controller.values.motion,"boolean")
            compare(toggle.checked,false)
        }
        function test_search_navigates_and_reveals_advanced_row(){
            page.setSectionExpanded(3,4,false)
            const field=findChild(page,"settingsSearch")
            field.text="TEST sync offset"
            compare(page.searchResults.length,1)
            waitForRendering(page)
            const hit=findChild(page,"search-lyrics/offset")
            const heading=findChild(page,"search-group-3/4")
            verify(hit)
            verify(heading)
            mouseClick(heading)
            compare(hit.visible,false)
            mouseClick(heading)
            compare(hit.visible,true)
            mouseClick(hit,hit.width/2,hit.height/2)
            compare(page.activeGroup,3);compare(page.activeSection,4)
            verify(page.advancedExpanded)
            compare(page.isCollapsed(3,4),false)
            tryVerify(function(){return !!findChild(page,"setting-lyrics/offset")})
            compare(page.highlightedKey,"lyrics/offset")
            compare(field.text,"")
        }
        function test_scoped_parameters_respect_inheritance(){
            page.navigate(4,2)
            page.appearanceScope="dock"
            tryVerify(function(){return !!findChild(page,"editor-glassMotion")})
            const toggle=findChild(page,"editor-glassMotion")
            verify(toggle);compare(toggle.enabled,false)
            controller.setAppearanceInherited("dock",false)
            tryCompare(toggle,"enabled",true)
            waitForRendering(page)
            mouseClick(toggle,toggle.width/2,toggle.height/2)
            compare(controller.appearance.glassMotion,false)
        }
        function test_a_cold_category_reveals_options(){
            page.motion=true
            page.navigate(5,0)
            const cache=findChild(page,"settings-group-cache-5")
            verify(cache)
            tryVerify(function(){return cache.reveal>0&&cache.reveal<1})
            tryCompare(cache,"reveal",1)
            page.motion=false
        }
        function test_color_palette_commits_and_cancels(){
            const swatch=findChild(page,"pick-color-testColor"),picker=findChild(page,"settingsColorPicker")
            verify(swatch);verify(picker)
            mouseClick(swatch)
            tryCompare(picker,"opened",true)
            compare(picker.popupType,Popup.Item)
            const plane=findChild(picker.contentItem,"settingsColorPlane")
            verify(plane&&plane.width>0)
            compare(plane.width,plane.height)
            verify(picker.readColor("#7f1a3c5d"))
            picker.accept()
            compare(controller.values.testColor,"#7f1a3c5d")
            tryCompare(picker,"visible",false)
            mouseClick(swatch)
            tryCompare(picker,"opened",true)
            verify(picker.readColor("#ffaa33"))
            picker.reject()
            compare(controller.values.testColor,"#7f1a3c5d")
        }
        function test_action_routes_to_host(){
            page.runAction({key:"test-search",action:"searchDevices"})
            compare(searchSpy.count,1)
        }
        function test_global_and_settings_animation_speeds_compose(){
            page.motion=true
            compare(page.duration(720),720)
            controller.setSetting("animation/speed",2)
            compare(page.duration(720),360)
            controller.setSetting("animation/settings",.5)
            compare(page.duration(720),720)
            page.motion=false
            compare(page.duration(720),0)
        }
        function test_enum_commits_underlying_value(){
            const choice=findChild(page,"enum-language")
            verify(choice);choice.forceActiveFocus()
            keyClick(Qt.Key_Down)
            compare(controller.values.language,"zh_CN")
        }
        function test_numeric_editor_validates_bounds(){
            page.navigate(3,4);page.expandAdvanced();waitForRendering(page)
            tryVerify(function(){return !!findChild(page,"number-lyrics/offset")})
            const field=findChild(page,"number-lyrics/offset")
            verify(field);field.forceActiveFocus();field.text="-300";keyClick(Qt.Key_Return)
            verify(controller.values["lyrics/offset"]===undefined)
            tryVerify(function(){return controller.values["lyrics/offset"]===-300})
            field.text="-99999";keyClick(Qt.Key_Return)
            compare(controller.values["lyrics/offset"],-300)
            compare(field.text,"-300")
        }
        function test_shortcut_captures_real_key_chord(){
            const field=findChild(page,"shortcut-shortcut")
            verify(field);field.forceActiveFocus();keyClick(Qt.Key_L,Qt.ControlModifier|Qt.AltModifier)
            compare(controller.values.shortcut,"Ctrl+Alt+L")
        }
        function test_sections_share_one_page_and_collapse(){
            const section=findChild(page,"section-0/0")
            const heading=findChild(page,"section-heading-0/0")
            verify(section);verify(heading)
            const height=section.height
            mouseClick(heading,heading.width/2,heading.height/2)
            compare(page.isCollapsed(0,0),true)
            tryVerify(function(){return section.height<height})
            mouseClick(heading,heading.width/2,heading.height/2)
            compare(page.isCollapsed(0,0),false)
        }
        function test_category_and_hidden_indexes_are_searchable(){
            const field=findChild(page,"settingsSearch")
            field.text="tongyong"
            verify(page.searchResults.length>0)
            verify(page.searchResults.some(function(row){return row.group===0}))
            field.text="歌词"
            verify(page.searchResults.some(function(row){return row.group===3}))
            field.text="Automatic matching"
            verify(page.searchResults.some(function(row){return row.group===3&&row.section===1}))
        }
        function test_provider_test_and_enable_are_live(){
            page.navigate(3,0);waitForRendering(page)
            const testButton=findChild(page,"provider-test-lrclib")
            const enabled=findChild(page,"provider-enabled-lrclib")
            verify(testButton);verify(enabled)
            mouseClick(testButton,testButton.width/2,testButton.height/2)
            compare(controller.lastProviderTest,"lrclib")
            mouseClick(enabled,enabled.width/2,enabled.height/2)
            compare(controller.values["lyrics/providers/lrclib/enabled"],false)
        }
        function test_provider_drag_persists_priority(){
            controller.setSetting("lyrics/providerPriority","lrclib,netease")
            page.navigate(3,0);waitForRendering(page)
            const grip=findChild(page,"provider-drag-lrclib")
            verify(grip)
            mousePress(grip,grip.width/2,grip.height/2,Qt.LeftButton)
            mouseMove(grip,grip.width/2,grip.height/2+20,30)
            mouseMove(grip,grip.width/2,grip.height/2+94,30)
            verify(grip.dragActive)
            mouseRelease(grip,grip.width/2,grip.height/2+94,Qt.LeftButton)
            compare(controller.values["lyrics/providerPriority"],"netease,lrclib")
            compare(page.providerRows[0].id,"netease")
        }
        function test_cover_provider_test_toggle_and_drag(){
            controller.setSetting("cover/source","netease,qq,musicbrainz")
            page.navigate(2,0);waitForRendering(page)
            tryVerify(function(){return findChild(page,"cover-provider-test-netease")!==null})
            const testButton=findChild(page,"cover-provider-test-netease")
            const toggle=findChild(page,"cover-provider-enabled-netease")
            verify(testButton);verify(toggle)
            wait(200);page.revealItem(testButton);waitForRendering(page)
            mouseClick(testButton,testButton.width/2,testButton.height/2)
            compare(controller.lastCoverTest,"netease")
            mouseClick(toggle,toggle.width/2,toggle.height/2)
            compare(controller.values["cover/providers/netease/enabled"],false)
            const grip=findChild(page,"cover-provider-drag-netease")
            verify(grip)
            mousePress(grip,grip.width/2,grip.height/2,Qt.LeftButton)
            mouseMove(grip,grip.width/2,grip.height/2+20,30)
            mouseMove(grip,grip.width/2,grip.height/2+75,30)
            verify(grip.dragActive)
            mouseRelease(grip,grip.width/2,grip.height/2+75,Qt.LeftButton)
            compare(controller.values["cover/source"],"qq,netease,musicbrainz")
        }
    }
}
