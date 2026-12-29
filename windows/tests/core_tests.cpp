#include "Bridge.h"
#include "ReleaseUpdate.h"
#include <QCoreApplication>
#include <QImage>
#include <QDebug>
#include <QTemporaryDir>
#include <QJSEngine>
#include <QElapsedTimer>
#include <QTcpServer>
#include <QTcpSocket>
#include <QEventLoop>
class UpdateTests {
public:static bool rejectsCorruptDownload(Bridge &bridge){
 bridge.m_updateNetwork.setProxy(QNetworkProxy::NoProxy);
 QTcpServer server;if(!server.listen(QHostAddress::LocalHost))return false;
 QObject::connect(&server,&QTcpServer::newConnection,&server,[&server]{auto client=server.nextPendingConnection();QObject::connect(client,&QTcpSocket::readyRead,client,[client]{client->readAll();client->write("HTTP/1.1 200 OK\r\nContent-Length: 10\r\nConnection: close\r\n\r\nnot-an-exe");client->disconnectFromHost();});QObject::connect(client,&QTcpSocket::disconnected,client,&QObject::deleteLater);});
 bridge.m_updateAsset=QJsonObject{{"browser_download_url",QString("http://127.0.0.1:%1/update").arg(server.serverPort())},{"size",10},{"digest","sha256:"+QString(64,'f')}};
 QEventLoop loop;bool error=false;
 auto connection=QObject::connect(&bridge,&Bridge::notification,&loop,[&](const QString &message){error=message.contains("verification failed");loop.quit();});
 QTimer::singleShot(5000,&loop,&QEventLoop::quit);bridge.installUpdate();loop.exec();QObject::disconnect(connection);
 return error&&!bridge.updateBusy();
 }
};
int main(int argc,char **argv){QCoreApplication app(argc,argv);QTemporaryDir dir;QSettings::setDefaultFormat(QSettings::IniFormat);QSettings::setPath(QSettings::IniFormat,QSettings::UserScope,dir.path());app.setOrganizationName("DmlTests");app.setApplicationName("isolated");auto rows=Bridge::parseLyrics("[00:02.50]B\n[00:01.005][00:03]A\n[offset:-5]");if(rows.size()!=3||rows[0].toMap()["time"].toLongLong()!=1000||rows[1].toMap()["time"].toLongLong()!=2495)return 1;auto ttml=Bridge::parseLyrics("<tt><body><p begin=\"00:00:01.500\">Hello <span>world</span></p></body></tt>");if(ttml.size()!=1||ttml[0].toMap()["time"].toLongLong()!=1500||ttml[0].toMap()["text"]!="Hello world")return 2;if(!Bridge::parseLyrics("<tt><p begin=\"1s\">broken").isEmpty())return 3;
 auto words=Bridge::parseLyrics("[00:01.00]<00:01.00>Hello <00:01.50>world");auto segments=words[0].toMap()["words"].toList();if(segments.size()!=2||segments[1].toMap()["time"]!=1500||words[0].toMap()["text"]!="Hello world")return 4;
 auto timed=Bridge::parseLyrics("<tt><p begin=\"1s\"><span begin=\"1s\">A</span><span begin=\"1.5s\">B</span></p></tt>");if(timed[0].toMap()["words"].toList().size()!=2)return 5;
 Bridge bridge;bridge.setSetting("glass",99.);bridge.setSetting("lyricSize",-20);bridge.setSetting("lyrics/offset",-20000);bridge.setSetting("media/smtc","wrong");bridge.setSetting("arbitrary","blocked");if(bridge.setting("glass").toDouble()!=.5||bridge.setting("lyricSize").toInt()!=18||bridge.setting("lyrics/offset").toInt()!=-10000||bridge.setting("media/smtc").isValid()||bridge.setting("arbitrary").isValid())return 6;bridge.connectDevice("ws://127.0.0.1","invalid","");if(bridge.online())return 7;
 QJSEngine engine;QJSEngine::setObjectOwnership(&bridge,QJSEngine::CppOwnership);engine.globalObject().setProperty("backend",engine.newQObject(&bridge));if(engine.evaluate("backend.setSetting('motion', false); backend.setSetting('light', true)").isError()||bridge.setting("motion",true).toBool()||!bridge.setting("light",false).toBool())return 8;bridge.setSetting("showLyrics",QVariant::fromValue(QJSValue(false)));if(bridge.setting("showLyrics",true).toBool())return 9;
 // Legacy profiles may have home lyrics disabled by the former Dock action.
 bridge.setSetting("home/layout",1);if(bridge.setting("showLyrics",true).toBool())return 70;
 bridge.setSetting("home/layout",2);if(!bridge.setting("showLyrics",false).toBool())return 71;
 bridge.setSetting("showLyrics",false);bridge.setSetting("home/layout",0);if(!bridge.setting("showLyrics",false).toBool())return 72;
 bridge.setSetting("showLyrics",false);if(bridge.setting("showLyrics",true).toBool())return 73;
 QByteArray fingerprint,clientNonce,serverNonce;for(int i=0;i<32;++i){fingerprint+=char(i);clientNonce+=char(i+32);serverNonce+=char(i+64);}if(Bridge::sasCode(fingerprint,clientNonce,serverNonce,"test-client")!="363475"||!Bridge::sasCode({},clientNonce,serverNonce,"test-client").isEmpty())return 10;
 QSettings persisted;persisted.setValue("preferences/light",QString("false"));persisted.setValue("preferences/motion",QString("true"));persisted.setValue("preferences/glass",QString("0.25"));persisted.sync();Bridge reloaded;if(reloaded.setting("light").metaType().id()!=QMetaType::Bool||reloaded.setting("light").toBool()||reloaded.setting("motion").metaType().id()!=QMetaType::Bool||!reloaded.setting("motion").toBool()||reloaded.setting("glass").metaType().id()!=QMetaType::Double||reloaded.setting("glass").toDouble()!=.25)return 11;
 auto hueDistance=[](QColor a,QColor b){const double d=std::abs(a.hslHueF()-b.hslHueF());return std::min(d,1.-d);};
 QImage warm(80,80,QImage::Format_RGB32);warm.fill(QColor("#e47432"));auto warmPalette=CoverPalette::fromImage(warm);if(warmPalette.primary.hslHueF()>.15||warmPalette.primary.hslSaturationF()<.5)return 12;
 QImage cool(80,80,QImage::Format_RGB32);cool.fill(QColor("#3679d8"));auto coolPalette=CoverPalette::fromImage(cool);if(coolPalette.primary.hslHueF()<.5||coolPalette.primary.hslHueF()>.7||coolPalette.primary.hslSaturationF()<.5)return 13;
 QImage opposite(80,80,QImage::Format_RGB32);for(int y=0;y<80;++y)for(int x=0;x<80;++x)opposite.setPixelColor(x,y,QColor(x<40?"#eb284b":"#24cbd5"));auto distinct=CoverPalette::fromImage(opposite);if(distinct.primary.hslSaturationF()<.5||distinct.secondary.hslSaturationF()<.5||hueDistance(distinct.primary,distinct.secondary)<.25)return 14;
 QImage neutral(80,80,QImage::Format_RGB32);for(int y=0;y<80;++y)for(int x=0;x<80;++x)neutral.setPixelColor(x,y,QColor(x<40?"#171717":"#eeeeee"));auto mono=CoverPalette::fromImage(neutral);if(mono.primary.hslSaturationF()>.01||mono.secondary.hslSaturationF()>.01||mono.deep.hslSaturationF()>.01)return 15;
 QImage pale(80,80,QImage::Format_RGB32);pale.fill(QColor("#eed5e5"));auto palePalette=CoverPalette::fromImage(pale);if(palePalette.primary.hslSaturationF()<.15||palePalette.primary.lightnessF()>.65||palePalette.deep.lightnessF()>.17)return 16;
 // Neutral lighting is gated by the source gamut, never saturation alone.
 QImage saturated(80,80,QImage::Format_RGB32);saturated.fill(QColor("#ff2400"));auto saturatedPalette=CoverPalette::fromImage(saturated);if(saturatedPalette.monochromeStrength<.99||saturatedPalette.primary.hslSaturationF()<.77)return 80;
 QImage darkBlue(80,80,QImage::Format_RGB32);darkBlue.fill(QColor("#051a40"));if(CoverPalette::fromImage(darkBlue).monochromeStrength<.99)return 81;
 if(distinct.monochromeStrength!=0||mono.monochromeStrength!=0||palePalette.monochromeStrength!=0||CoverPalette::fromImage(QImage()).monochromeStrength!=0)return 82;
 QImage richWarm(80,80,QImage::Format_RGB32);for(int y=0;y<80;++y)for(int x=0;x<80;++x)richWarm.setPixelColor(x,y,QColor::fromHslF(x<27?.04:x<54?.94:.79,.85,.45));if(CoverPalette::fromImage(richWarm).monochromeStrength!=0)return 83;
 // A small second hue still represents genuine colour variety; neutral
 // borders do not dilute the measured population of colourful pixels.
 QImage twoHues(80,80,QImage::Format_RGB32);for(int y=0;y<80;++y)for(int x=0;x<80;++x)twoHues.setPixelColor(x,y,QColor(x<72?"#ff2400":"#2450ff"));if(CoverPalette::fromImage(twoHues).monochromeStrength!=0)return 84;
 QImage nearRed(80,80,QImage::Format_RGB32);for(int y=0;y<80;++y)for(int x=0;x<80;++x)nearRed.setPixelColor(x,y,QColor::fromHslF(x<40?.99:.01,.9,.45));if(CoverPalette::fromImage(nearRed).monochromeStrength<.99)return 85;
 QImage sparse(80,80,QImage::Format_RGB32);sparse.fill(Qt::black);for(int y=0;y<4;++y)for(int x=0;x<80;++x)sparse.setPixelColor(x,y,Qt::red);if(CoverPalette::fromImage(sparse).monochromeStrength!=0)return 86;
 QImage night(96,96,QImage::Format_RGB32);night.fill(QColor("#08162e"));
 for(int y=0;y<96;++y)for(int x=0;x<96;++x){
  if(y>=72&&y<78)night.setPixelColor(x,y,QColor("#c98e45"));
  else if(x>=25&&x<42&&y>=8&&y<62)night.setPixelColor(x,y,QColor("#1d7283"));
 }
 const auto nightPalette=CoverPalette::fromImage(night);
 if(hueDistance(nightPalette.primary,QColor("#08162e"))>.07||
    hueDistance(nightPalette.secondary,QColor("#c98e45"))>.04||
    hueDistance(nightPalette.accent,QColor("#1d7283"))>.04||
    nightPalette.monochromeStrength!=0)return 87;
 for(int i=1;i<argc;++i){const QImage cover(QString::fromLocal8Bit(argv[i]));if(cover.isNull())return 17;const auto palette=CoverPalette::fromImage(cover);QElapsedTimer timer;timer.start();for(int n=0;n<100;++n)CoverPalette::fromImage(cover);qInfo()<<"Actual cover palette:"<<palette.primary.name()<<palette.secondary.name()<<palette.accent.name()<<palette.deep.name()<<"monochrome strength:"<<palette.monochromeStrength<<"mean sampling us:"<<timer.nsecsElapsed()/100000.;}

 bridge.setAppearance("global","glassBlur",3.6);bridge.setAppearance("dock","glassBlur",7.2);
 if(bridge.appearanceConfig("dock")["glassBlur"].toDouble()!=3.6)return 18;
 bridge.setAppearanceInherited("dock",false);if(bridge.appearanceConfig("dock")["glassBlur"].toDouble()!=7.2)return 19;
 bridge.setAppearance("dock","glassBlur",-1);if(bridge.appearanceConfig("dock")["glassBlur"].toDouble()!=7.2)return 20;
 bridge.setSetting("theme/controlTone","light");
 if(bridge.setting("theme/controlTone").toString()!="light")return 120;
 if(bridge.appearanceConfig("global")["glassTone"].toString()!="light"||
    bridge.appearanceConfig("dock")["glassTone"].toString()!="light")return 121;
 if(QColor(bridge.accent()).lightnessF()<=0.75)return 122;
 bridge.setSetting("theme/controlTone","invalid");
 if(bridge.setting("theme/controlTone").toString()!="light")return 123;
 bridge.setSetting("theme/controlTone","dark");
 if(bridge.appearanceConfig("dock")["glassTone"].toString()!="dark")return 124;
 bridge.setSetting("theme/controlTone","auto");
 if(qAbs(QColor(bridge.accent()).lightnessF()-0.68)>0.03)return 125;
 const auto settingsFile=QUrl::fromLocalFile(dir.filePath("settings.json"));bridge.exportSettings(settingsFile);
 bridge.resetAppearance("dock");bridge.resetAppearance("global");bridge.importSettings(settingsFile);
 if(bridge.appearanceInherited("dock")||bridge.appearanceConfig("dock")["glassBlur"].toDouble()!=7.2||bridge.appearanceConfig("global")["glassBlur"].toDouble()!=3.6)return 21;
 bridge.setSetting("lyrics/activeScale",1.18);bridge.setSetting("desktopLyrics/activeScale",1.02);bridge.saveLyricPreset("TEST style");
 bridge.setSetting("lyrics/activeScale",1.);bridge.applyLyricPreset("TEST style");if(qAbs(bridge.setting("lyrics/activeScale").toDouble()-1.18)>.001||qAbs(bridge.setting("desktopLyrics/activeScale").toDouble()-1.02)>.001)return 22;
 bridge.renameLyricPreset("TEST style","TEST renamed");bridge.exportSettings(settingsFile);bridge.deleteLyricPreset("TEST renamed");bridge.importSettings(settingsFile);bridge.setSetting("lyrics/activeScale",1.);bridge.applyLyricPreset("TEST renamed");if(qAbs(bridge.setting("lyrics/activeScale").toDouble()-1.18)>.001)return 23;
 bridge.resetLyricSettings("main");if(bridge.setting("lyrics/activeScale").isValid()||qAbs(bridge.setting("desktopLyrics/activeScale").toDouble()-1.02)>.001)return 24;
 bridge.setSetting("lyrics/providerPriority","qq,phone,netease,kugou,lrclib");if(bridge.setting("lyrics/providerPriority").toString()!="qq,phone,netease,kugou,lrclib")return 25;
 bridge.setSetting("lyrics/providerPriority","netease,qq,kugou,lrclib");if(bridge.setting("lyrics/providerPriority").toString()!="phone,netease,qq,kugou,lrclib")return 26;
 bridge.setSetting("cover/source","musicbrainz");if(bridge.setting("cover/source").toString()!="musicbrainz,netease,qq")return 74;
 bridge.setSetting("cover/source","qq,netease,musicbrainz");if(bridge.setting("cover/source").toString()!="qq,netease,musicbrainz")return 75;
 bridge.setSetting("cover/source","unknown,netease,qq");if(bridge.setting("cover/source").toString()!="qq,netease,musicbrainz")return 76;
 bridge.setSetting("cover/providers/qq/enabled",false);if(bridge.setting("cover/providers/qq/enabled",true).toBool())return 77;
 // Material ranges, preset persistence and scoped inheritance must remain real.
 bridge.applyAppearancePreset("optical");
 auto optical=bridge.appearanceConfig("global");
 if(qAbs(optical["glassDispersion"].toDouble()-.23)>.0001||!optical["backgroundFill"].toBool())return 80;
 bridge.setAppearance("global","backgroundFillStrength",.7);
 bridge.setAppearance("global","backgroundFillStrength",2.);
 bridge.setAppearance("global","backgroundSoftness",.9);
 bridge.setAppearance("global","backgroundSoftness",-1.);
 if(qAbs(bridge.appearanceConfig("global")["backgroundFillStrength"].toDouble()-.7)>.0001||qAbs(bridge.appearanceConfig("global")["backgroundSoftness"].toDouble()-.9)>.0001)return 81;
 bridge.exportSettings(settingsFile);bridge.applyAppearancePreset("balanced");bridge.importSettings(settingsFile);
 if(qAbs(bridge.appearanceConfig("global")["glassDispersion"].toDouble()-.23)>.0001)return 82;
 if(ReleaseUpdate::newer("v1.1","1.1.0")||ReleaseUpdate::newer("v1.0","1.1.0")||ReleaseUpdate::newer("v1.2-beta","1.1.0")||!ReleaseUpdate::newer("v1.10","1.9.9"))return 90;
 if(!ReleaseUpdate::asset(QJsonObject{{"tag_name","v9.0"},{"assets",QJsonArray{QJsonObject{{"name","DroidMediaLink-9-windows-x64-setup.exe"},{"browser_download_url","https://evil.test/file.exe"},{"size",10},{"digest","sha256:"+QString(64,'a')}}}}}).isEmpty())return 91;
 QJsonObject installer{{"name","DroidMediaLink-1.2-windows-x64-setup.exe"},{"browser_download_url","https://github.com/XHZ-Steve/DroidMediaLink/releases/download/v1.2/setup.exe"},{"size",123},{"digest","sha256:"+QString(64,'a')}};
 QJsonObject release{{"assets",QJsonArray{installer}}};if(ReleaseUpdate::asset(release).isEmpty())return 92;
 release["prerelease"]=true;if(!ReleaseUpdate::asset(release).isEmpty())return 93;
 if(!UpdateTests::rejectsCorruptDownload(bridge))return 94;
 {
  const auto srcCover=dir.filePath("src-cover.png");
  QImage img(32,32,QImage::Format_RGBA8888);img.fill(QColor("#4a7c9b"));
  if(!img.save(srcCover,"PNG"))return 95;
  bridge.previewMediaForTest(QJsonObject{{"artist","A/B"},{"title","Title:1?"}});
  bridge.previewCoverForTest(srcCover);
  if(bridge.artworkSuggestedName()!="AB - Title1"||bridge.artworkSuffix()!="png")return 96;
  const auto savedPng=dir.filePath("saved.png"),savedJpg=dir.filePath("saved.jpg");
  if(!bridge.saveArtwork(QUrl::fromLocalFile(savedPng))||!bridge.saveArtwork(QUrl::fromLocalFile(savedJpg)))return 97;
  QImage pngLoaded(savedPng),jpgLoaded(savedJpg);
  if(pngLoaded.size()!=QSize(32,32)||jpgLoaded.size()!=QSize(32,32))return 98;
 }
 {
  bridge.setSetting("taskbarCapsule/enabled",true);
  bridge.setSetting("taskbarCapsule/anchor","center");
  bridge.setSetting("taskbarCapsule/anchor","invalid");
  bridge.setSetting("taskbarCapsule/offsetX",9999);
  bridge.setSetting("taskbarCapsule/offsetY",-999);
  bridge.setSetting("taskbarCapsule/locked",false);
  if(!bridge.setting("taskbarCapsule/enabled",false).toBool()||
     bridge.setting("taskbarCapsule/anchor","left").toString()!="center"||
     bridge.setting("taskbarCapsule/offsetX",0).toInt()!=2000||
     bridge.setting("taskbarCapsule/offsetY",0).toInt()!=-200||
     bridge.setting("taskbarCapsule/locked",true).toBool())return 99;
 }
 qInfo()<<"LRC, word timings, TTML, settings, WSS and warm/cool/complementary/monochrome/pale/source-gamut cover palette checks passed";return 0;}
