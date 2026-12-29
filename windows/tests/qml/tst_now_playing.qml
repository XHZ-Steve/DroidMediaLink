import QtQuick
import QtTest
import "../../qml/home" as UI
Item {
    id:host;width:900;height:620
    QtObject {
        id:controller
        property var values:({"home/layout":0,"showLyrics":true,"lyrics/fadeTop":0,"lyrics/fadeBottom":0})
        property int revision:0
        property url artwork:""
        property string ambientPrimary:"#6d829e"
        property string title:"TEST album title"
        property string artist:"TEST artist"
        property string appName:"TEST player"
        property bool online:true
        property bool lyricsLoading:false
        property var lyrics:[{time:1000,end:5000,text:"TEST first lyric"},{time:5000,end:9000,text:"TEST next lyric"}]
        property int currentLine:0
        property real lyricPosition:1000
        function setting(key,fallback){return values[key]===undefined?fallback:values[key]}
        function setSetting(key,value){const next=Object.assign({},values);next[key]=value;values=next;revision++}
        function setLyricsVisible(surface,visible){}
    }
    UI.NowPlayingCanvas{id:canvas;anchors.fill:parent;controller:controller;settingsRevision:controller.revision;motion:true}
    TestCase {
        name:"NowPlayingLayouts";when:windowShown
        function init(){const clean=Object.assign({},controller.values);Object.keys(clean).forEach(function(key){if(key.indexOf("home/layouts/")===0)delete clean[key]});controller.values=clean;controller.revision++;controller.title="TEST album title";controller.artist="TEST artist";controller.appName="TEST player";controller.setSetting("home/layout",0);tryCompare(canvas,"changingLayout",false,1500)}
        function cleanup(){tryVerify(function(){return canvas.localMode===-1&&!canvas.changingLayout},1500)}
        function test_cover_cycles_three_persistent_modes(){
            const cover=findChild(canvas,"heroArtwork");const control=findChild(canvas,"coverLayoutSwitch");const lyrics=findChild(canvas,"homeLyrics");const view=findChild(lyrics,"homeLyricView")
            verify(cover);verify(control);verify(lyrics);verify(view);compare(canvas.mode,0);compare(view.singleLine,true);compare(view.originalFocus,1)
            const centered=cover.x+cover.width/2;verify(Math.abs(centered-canvas.width/2)<1)
            mouseClick(control,control.width/2,control.height/2);tryCompare(canvas,"mode",1);tryVerify(function(){return controller.values["home/layout"]===1},1500);tryCompare(canvas,"changingLayout",false,1500)
            compare(lyrics.visible,false);compare(controller.values.showLyrics,true)
            mouseClick(control,control.width/2,control.height/2);tryCompare(canvas,"mode",2);tryVerify(function(){return controller.values["home/layout"]===2},1500);tryCompare(canvas,"changingLayout",false,1500)
            compare(view.singleLine,false);compare(view.originalFocus,0);compare(lyrics.visible,true)
            mouseClick(control,control.width/2,control.height/2);tryCompare(canvas,"mode",0);tryVerify(function(){return controller.values["home/layout"]===0},1500);tryCompare(canvas,"changingLayout",false,1500)
            compare(view.singleLine,true);compare(view.originalFocus,1)
            tryVerify(function(){return Math.abs(cover.x+cover.width/2-canvas.width/2)<1},1500,"Cover must settle at canvas center")
        }
        function test_click_starts_motion_same_frame(){
            const control=findChild(canvas,"coverLayoutSwitch"),lyrics=findChild(canvas,"homeLyrics"),view=findChild(lyrics,"homeLyricView")
            verify(control);verify(lyrics);verify(view)
            mouseClick(control,control.width/2,control.height/2)
            verify(canvas.changingLayout===true,"Cover click must start layout motion immediately")
            tryVerify(function(){return canvas.transitionProgress>0&&canvas.transitionProgress<1},60,"Layout transition must advance immediately")
            verify(view.visible===true&&lyrics.opacity>0&&lyrics.opacity<1,"Single-line lyrics must fade out smoothly from mode 0 to mode 1")
            // Clicking again mid-transition must immediately advance mode without waiting or twitching
            const xBefore=findChild(canvas,"heroArtwork").x
            mouseClick(control,control.width/2,control.height/2)
            compare(canvas.mode,2)
            verify(canvas.changingLayout===true)
            verify(Math.abs(findChild(canvas,"heroArtwork").x-xBefore)<.01,"Mid-flight click must not cause position jump")
            tryCompare(canvas,"changingLayout",false,1500)
            tryVerify(function(){return controller.values["home/layout"]===2},1500)
            // After persistLayout settles, mode must remain stable with no spurious reverse animation
            wait(120)
            compare(canvas.mode,2)
            compare(canvas.changingLayout,false)
        }
        function test_artwork_right_click_requests_menu_without_switching_layout(){
            const control=findChild(canvas,"coverLayoutSwitch")
            verify(control)
            let requested=0
            function handler(item,x,y){++requested}
            canvas.artworkMenuRequested.connect(handler)
            mouseClick(control,control.width/2,control.height/2,Qt.RightButton)
            tryVerify(function(){return requested===1},500)
            canvas.artworkMenuRequested.disconnect(handler)
            compare(canvas.mode,0)
            compare(canvas.changingLayout,false)
        }
        function test_returning_lyric_uses_single_masked_view(){
            controller.lyrics=[{time:1000,end:5000,text:"短歌词"},{time:5000,end:9000,text:"下一句"}]
            controller.setSetting("home/layout",2);tryCompare(canvas,"changingLayout",false,1500)
            const view=findChild(canvas,"homeLyricView")
            verify(view)
            verify(findChild(canvas,"compactHomeLyrics")===null,"Must not create a second lyric view")
            verify(findChild(canvas,"originalLyricMorph")===null,"Must not create a separate morph overlay")
            const cover=findChild(canvas,"heroArtwork"),startX=cover.x
            compare(view.originalFocus,0)
            const startLyricX=view.mapToItem(canvas,view.primaryRect.x,view.primaryRect.y).x
            canvas.nextLayout()
            tryVerify(function(){return canvas.changingLayout&&canvas.transitionProgress>0},250)
            verify(view.originalFocus>0&&view.originalFocus<1,"Focus mask must close smoothly onto the current line")
            let minX=startLyricX,lastX=startLyricX
            for(let f=0;f<24&&canvas.changingLayout;f++){
                const curX=view.mapToItem(canvas,view.primaryRect.x,view.primaryRect.y).x
                verify(curX<=lastX+0.5,"Returning lyric must not bounce back right mid-flight: cur="+curX+" last="+lastX)
                lastX=curX;if(curX<minX)minX=curX
                wait(16)
            }
            tryCompare(canvas,"changingLayout",false,1500)
            const endLyricX=view.mapToItem(canvas,view.primaryRect.x,view.primaryRect.y).x
            verify(minX>=endLyricX-1.5,"Returning lyric must not overshoot past its resting position: min="+minX+" end="+endLyricX)
            compare(view.originalFocus,1)
            compare(view.singleLine,true)
            controller.lyrics=[{time:1000,end:5000,text:"TEST first lyric"},{time:5000,end:9000,text:"TEST next lyric"}]
        }
        function test_returning_scrolled_long_lyric_preserves_mask(){
            controller.setSetting("lyrics/longLine","scroll")
            controller.lyrics=[
                {time:0,end:2000,text:"Previous short line"},
                {time:2000,end:10000,text:"This is an extraordinarily long lyric line that scrolls all the way to the very end before switching layout to single line mode!"},
                {time:10000,end:15000,text:"Next short line"}
            ]
            controller.currentLine=1
            controller.lyricPosition=9900
            controller.setSetting("home/layout",2);tryCompare(canvas,"changingLayout",false,1500)
            const lyrics=findChild(canvas,"homeLyrics"),view=findChild(lyrics,"homeLyricView")
            verify(lyrics&&view)
            tryVerify(function(){return view.primaryScrolling===true},500,"Long line must be scrolling in mode 2")
            verify(view.primaryRect.x>=-0.5,"Visible primaryRect.x must not be shifted negative by scrollOffset: "+view.primaryRect.x)
            verify(view.primaryRect.width<=view.width+1,"Visible primaryRect.width must match scroll viewport: "+view.primaryRect.width+" vs "+view.width)
            canvas.nextLayout()
            tryVerify(function(){return canvas.changingLayout&&canvas.transitionProgress>0},250)
            for(let f=0;f<24&&canvas.changingLayout;f++){
                verify(Math.abs(view.x)<0.5,"Returning scrolled lyric must keep view.x anchored to homeLyrics: view.x="+view.x)
                verify(view.primaryRect.x>=-0.5,"Mid-flight primaryRect.x must stay inside view: "+view.primaryRect.x)
                wait(16)
            }
            tryCompare(canvas,"changingLayout",false,1500)
            compare(view.singleLine,true)
            controller.setSetting("lyrics/longLine","wrap")
            controller.currentLine=0
            controller.lyricPosition=1000
            controller.lyrics=[{time:1000,end:5000,text:"TEST first lyric"},{time:5000,end:9000,text:"TEST next lyric"}]
        }
        function test_geometry_interpolates_between_modes(){
            const cover=findChild(canvas,"heroArtwork");const x=cover.x
            controller.setSetting("home/layout",2);wait(50)
            const during=cover.x;verify(Math.abs(during-x)<canvas.width*.5)
            tryCompare(canvas,"changingLayout",false,1500);verify(Math.abs(cover.x-x)>10)
        }
        function test_all_surfaces_share_motion_clock(){
            const cover=findChild(canvas,"heroArtwork"),metadata=findChild(canvas,"trackMetadata"),title=findChild(canvas,"trackTitle")
            for(let mode=0;mode<3;mode++){
                canvas.nextLayout();tryVerify(function(){return canvas.transitionProgress>0&&canvas.transitionProgress<1})
                for(let frame=0;frame<24;frame++){
                    const from=canvas.fromGeometry,to=canvas.toGeometry,p=canvas.transitionProgress
                    const outward=to.cover.x<from.cover.x,travel=Math.abs(to.cover.x-from.cover.x)>1?canvas.coverTravel(p,outward):p
                    verify(Math.abs(cover.x-(from.cover.x+(to.cover.x-from.cover.x)*travel))<.01)
                    verify(Math.abs(metadata.x-(from.metadata.x+(to.metadata.x-from.metadata.x)*p))<.01)
                    const vertical=Math.abs(to.cover.x-from.cover.x)>1?canvas.metadataVertical(p,outward):p
                    const tx=from.titleX+(to.titleX-from.titleX)*travel
                    const clearance=Math.max(0,Math.min(1,(tx-cover.x-cover.width)/32)),released=clearance*clearance*(3-2*clearance)
                    const y=from.metadata.y+(to.metadata.y-from.metadata.y)*vertical
                    const expectedY=y+(Math.max(y,cover.y+cover.height+14)-y)*(1-released)
                    verify(Math.abs(metadata.y-expectedY)<.01)
                    const point=title.mapToItem(canvas,0,0)
                    const overlaps=point.x<cover.x+cover.width&&point.x+title.width>cover.x&&point.y<cover.y+cover.height&&point.y+title.height>cover.y
                    verify(!overlaps,"Artwork crossed the title: mode="+canvas.mode+" progress="+p+" cover="+JSON.stringify([cover.x,cover.y,cover.width,cover.height])+" title="+JSON.stringify([point.x,point.y,title.width,title.height]))
                    wait(20)
                }
                tryCompare(canvas,"changingLayout",false,1500)
                verify(Math.abs(cover.x-canvas.coverTarget.x)<.01)
                verify(Math.abs(metadata.y-canvas.metadataTarget.y)<.01)
            }
        }
        function test_interrupted_motion_starts_at_visible_geometry(){
            const cover=findChild(canvas,"heroArtwork"),metadata=findChild(canvas,"trackMetadata"),title=findChild(canvas,"trackTitle")
            for(let click=0;click<8;click++){
                const x=cover.x,y=metadata.y,titleX=title.mapToItem(canvas,0,0).x
                canvas.nextLayout()
                verify(Math.abs(cover.x-x)<.01,"Cover jumped on interruption")
                verify(Math.abs(metadata.y-y)<.01,"Metadata jumped on interruption")
                verify(Math.abs(title.mapToItem(canvas,0,0).x-titleX)<.01,"Title jumped on interruption")
                wait(55)
            }
            tryCompare(canvas,"changingLayout",false,1500)
            verify(Math.abs(cover.x-canvas.coverTarget.x)<.01)
        }
        function test_long_metadata_settles_without_tail_jump(){
            controller.title="A moderately long music title crossing the wrap boundary"
            const metadata=findChild(canvas,"trackMetadata")
            canvas.nextLayout();tryCompare(canvas,"changingLayout",false,1500)
            canvas.nextLayout();tryVerify(function(){return canvas.transitionProgress>.8})
            const target=canvas.toGeometry.metadata
            tryCompare(canvas,"changingLayout",false,1500)
            verify(Math.abs(metadata.y-target.y)<.01,"Metadata target moved at animation completion")
            verify(Math.abs(metadata.height-target.height)<.01,"Metadata height changed at animation completion")
            controller.artist="";controller.appName="";wait(50)
            verify(isFinite(metadata.height));verify(metadata.height>0)
        }
        function test_narrow_lyrics_remain_centered_and_focused(){
            host.width=520;host.height=520;controller.setSetting("home/layout",2)
            tryCompare(canvas,"changingLayout",false,1500)
            const lyrics=findChild(canvas,"homeLyricView"),timeline=findChild(lyrics,"lyricTimeline")
            compare(lyrics.alignment,"center")
            tryVerify(function(){return timeline.itemAtIndex(controller.currentLine)!==null})
            lyrics.recover();wait(550)
            const row=timeline.itemAtIndex(controller.currentLine),position=row.mapToItem(lyrics,0,0)
            verify(Math.abs(position.y+row.height/2-lyrics.height*lyrics.focusPosition)<2,"Current lyric drifted away from focus")
            host.width=900;host.height=620
        }
        function test_resize_invalidates_pending_layout_callback(){
            canvas.nextLayout();host.width=640;wait(80)
            compare(canvas.changingLayout,false);compare(canvas.transitionProgress,1)
            const cover=findChild(canvas,"heroArtwork")
            verify(Math.abs(cover.x+cover.width/2-canvas.width/2)<1)
            host.width=900
        }
        function test_track_update_invalidates_pending_layout_callback(){
            canvas.nextLayout();controller.title="TEST a newly delivered media title";wait(80)
            compare(canvas.changingLayout,false);compare(canvas.transitionProgress,1)
        }
        function test_title_and_lyric_ink_share_left_edge(){
            controller.setSetting("home/layout",2);controller.setSetting("home/layouts/2/alignment","left")
            controller.setSetting("lyrics/wordGlow",true);wait(550)
            const title=findChild(canvas,"trackTitle"),view=findChild(canvas,"homeLyricView"),timeline=findChild(view,"lyricTimeline")
            tryVerify(function(){return timeline.itemAtIndex(0)!==null})
            verify(view.inkOverhang>0)
            compare(timeline.parent.x,-view.inkOverhang)
            compare(timeline.parent.width,view.width+2*view.inkOverhang)
            compare(timeline.x,view.inkOverhang)
            const flow=findChild(timeline.itemAtIndex(0),"lyricWords")
            const glyph=flow.children.filter(function(item){return item.objectName==="lyricGlyph"})[0]
            verify(Math.abs(glyph.mapToItem(canvas,0,0).x-title.mapToItem(canvas,0,0).x)<1)
        }
        function test_alignment_presets_share_transition_clock(){
            controller.setSetting("home/layout",2);controller.setSetting("home/layouts/2/alignment","left");tryCompare(canvas,"changingLayout",false,1500)
            const title=findChild(canvas,"trackTitle"),view=findChild(canvas,"homeLyricView")
            const before=title.mapToItem(canvas,0,0).x
            controller.setSetting("home/layouts/2/alignment","right")
            verify(Math.abs(title.mapToItem(canvas,0,0).x-before)<1,"Preset must not jump before animation starts")
            wait(70);verify(canvas.changingLayout)
            verify(Math.abs(view.alignmentPosition-(1-canvas.textAlignment)/2)<.001)
            tryCompare(canvas,"changingLayout",false,1500);compare(view.alignmentPosition,1)
            controller.setSetting("home/layouts/2/alignment","left");tryCompare(canvas,"changingLayout",false,1500)
        }
        function test_layout_offsets_are_persistent_and_animated(){
            controller.setSetting("home/layout",2);tryCompare(canvas,"changingLayout",false,1500)
            const cover=findChild(canvas,"heroArtwork"),meta=findChild(canvas,"trackMetadata")
            const initial=cover.x,initialY=meta.y
            controller.setSetting("home/layouts/2/coverX",18)
            controller.setSetting("home/layouts/2/titleY",14)
            wait(45);verify(canvas.changingLayout);verify(Math.abs(cover.x-initial)<18)
            tryCompare(canvas,"changingLayout",false,1500);verify(Math.abs(cover.x-initial-18)<1);verify(Math.abs(meta.y-initialY-14)<1)
            controller.setSetting("home/layout",0);tryCompare(canvas,"changingLayout",false,1500)
            verify(Math.abs(cover.x+cover.width/2-canvas.width/2)<1)
            const x=titlePosition()
            controller.setSetting("home/layouts/0/titleX",18);tryCompare(canvas,"changingLayout",false,1500)
            verify(Math.abs(titlePosition()-x-18)<1,"Full-width layout must honor horizontal title offset")
            controller.setSetting("home/layouts/0/titleX",0)
            controller.setSetting("home/layouts/2/coverX",0);controller.setSetting("home/layouts/2/titleY",0)
        }
        function test_layout_element_and_overall_scales(){
            controller.setSetting("home/layout",0);tryCompare(canvas,"changingLayout",false,1500)
            const cover=findChild(canvas,"heroArtwork"),title=findChild(canvas,"trackTitle"),view=findChild(canvas,"homeLyricView")
            const baseCoverW=cover.width,baseTitlePx=title.font.pixelSize,baseLyricScale=view.scale
            controller.setSetting("home/layouts/0/coverScale",0.7);tryCompare(canvas,"changingLayout",false,1500)
            verify(cover.width<baseCoverW-10,"coverScale must resize artwork")
            controller.setSetting("home/layouts/0/titleScale",1.4);tryCompare(canvas,"changingLayout",false,1500)
            verify(title.font.pixelSize>baseTitlePx+4,"titleScale must resize title")
            controller.setSetting("home/layouts/0/lyricsScale",1.3);tryCompare(canvas,"changingLayout",false,1500)
            verify(view.scale>baseLyricScale*1.2,"lyricsScale must resize lyrics")
            controller.setSetting("home/layouts/0/coverScale",1.0)
            controller.setSetting("home/layouts/0/titleScale",1.0)
            controller.setSetting("home/layouts/0/lyricsScale",1.0)
            controller.setSetting("home/layouts/0/overallScale",0.75);tryCompare(canvas,"changingLayout",false,1500)
            verify(cover.width<baseCoverW-10,"overallScale must scale artwork")
            verify(title.font.pixelSize<baseTitlePx-2,"overallScale must scale title")
            verify(view.scale<baseLyricScale*0.85,"overallScale must scale lyrics")
            // Switching between layouts with different title scales must tween smoothly
            controller.setSetting("home/layouts/0/overallScale",1.0)
            controller.setSetting("home/layouts/0/titleScale",1.4);tryCompare(canvas,"changingLayout",false,1500)
            controller.setSetting("home/layouts/1/titleScale",1.0)
            canvas.nextLayout()
            tryVerify(function(){return canvas.changingLayout&&canvas.transitionProgress>0&&canvas.transitionProgress<1},200)
            verify(title.scale>1.02&&title.scale<1.42,"Title scale must tween smoothly across layout switch: scale="+title.scale)
            tryCompare(canvas,"changingLayout",false,1500)
            verify(Math.abs(title.scale-1.0)<.001,"Title visual scale must settle to 1.0")
        }
        function titlePosition(){return findChild(canvas,"trackTitle").mapToItem(canvas,0,0).x}
        function test_loading_feedback_fades_and_lyrics_enter(){
            controller.lyricsLoading=true;wait(220)
            const feedback=findChild(canvas,"lyricLoadingFeedback")
            verify(feedback.opacity>0);verify(canvas.contentReveal<.1)
            controller.lyricsLoading=false;wait(550)
            compare(feedback.visible,false);compare(canvas.contentReveal,1)
        }
    }
}
