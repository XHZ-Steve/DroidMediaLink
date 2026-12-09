#pragma once
#include <QVersionNumber>
#include <QUrl>
#include <QNetworkProxyFactory>
#include <QRegularExpression>
#include <QJsonObject>
#include <QJsonArray>
namespace ReleaseUpdate {
class SystemProxyFactory final:public QNetworkProxyFactory {
public:QList<QNetworkProxy> queryProxy(const QNetworkProxyQuery &query)override{return QNetworkProxyFactory::systemProxyForQuery(query);}
};
inline bool newer(QString remote,QString current){
 static const QRegularExpression syntax("^v?[0-9]+(\\.[0-9]+){0,3}$");
 if(!syntax.match(remote).hasMatch()||!syntax.match(current).hasMatch())return false;
 if(remote.startsWith('v'))remote.remove(0,1);if(current.startsWith('v'))current.remove(0,1);
 return QVersionNumber::compare(QVersionNumber::fromString(remote).normalized(),QVersionNumber::fromString(current).normalized())>0;
}
inline QJsonObject asset(const QJsonObject &release){
 if(release.value("draft").toBool()||release.value("prerelease").toBool())return {};
 for(const auto &value:release.value("assets").toArray()){
  auto item=value.toObject();const auto name=item.value("name").toString();
  const auto url=QUrl(item.value("browser_download_url").toString());
  if(name.startsWith("DroidMediaLink-")&&name.endsWith("-windows-x64-setup.exe")&&
     url.scheme()=="https"&&url.host()=="github.com"&&url.path().startsWith("/XHZ-Steve/DroidMediaLink/releases/download/")&&
     QRegularExpression("^sha256:[0-9a-fA-F]{64}$").match(item.value("digest").toString()).hasMatch()&&
     item.value("size").toInteger()>0&&item.value("size").toInteger()<=160*1024*1024)return item;
 }
 return {};
}
inline QString tagFromRedirectUrl(const QUrl &url){
 if(url.scheme()!="https"||url.host()!="github.com")return {};
 static const QRegularExpression re("^/XHZ-Steve/DroidMediaLink/releases/tag/(v?[0-9]+(?:\\.[0-9]+){0,3})$");
 const auto match=re.match(url.path());
 return match.hasMatch()?match.captured(1):QString();
}
inline QJsonObject assetFromChecksums(const QString &tag,const QString &checksums){
 static const QRegularExpression tagRe("^v?[0-9]+(?:\\.[0-9]+){0,3}$");
 if(!tagRe.match(tag).hasMatch())return {};
 static const QRegularExpression lineRe("^([0-9a-fA-F]{64})\\s+\\*?([^\\s/\\\\]+)$");
 for(const auto &raw:checksums.split('\n')){
  const auto match=lineRe.match(raw.trimmed());
  if(!match.hasMatch())continue;
  const auto hex=match.captured(1).toLower();
  const auto name=match.captured(2);
  if(name.startsWith("DroidMediaLink-")&&name.endsWith("-windows-x64-setup.exe")){
   return QJsonObject{
    {"name",name},
    {"browser_download_url","https://github.com/XHZ-Steve/DroidMediaLink/releases/download/"+tag+"/"+name},
    {"digest","sha256:"+hex},
    {"size",0}
   };
  }
 }
 return {};
}
}
