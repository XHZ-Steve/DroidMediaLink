package org.droidmedialink.android

import android.content.Context
import java.io.File
import java.net.URL
import javax.net.ssl.HttpsURLConnection
import java.security.MessageDigest
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext
import kotlin.coroutines.coroutineContext
import org.json.JSONObject

internal data class ReleaseAsset(val version:String,val url:String,val size:Long,val digest:String,val notes:String="")
internal object ReleaseUpdates {
 private fun compare(remote:String,current:String):Int? {
  val syntax=Regex("v?[0-9]+(\\.[0-9]+){0,3}")
  if(!syntax.matches(remote)||!syntax.matches(current))return null
  val a=remote.removePrefix("v").split('.').map { it.toLongOrNull()?:return null }
  val b=current.removePrefix("v").split('.').map { it.toLongOrNull()?:return null }
  for(i in 0 until maxOf(a.size,b.size)) { val result=a.getOrElse(i){0}.compareTo(b.getOrElse(i){0});if(result!=0)return result }
  return 0
 }
 fun newer(remote:String,current:String)=compare(remote,current)?.let{it>0}?:false
 fun canInstall(remote:String,code:Long,current:String,currentCode:Long)=code>currentCode&&(compare(remote,current)?.let{it>=0}?:false)
 data class InstalledVersion(val name:String,val code:Long)
 @Suppress("DEPRECATION") fun installedVersion(context:Context):InstalledVersion {
  val info=context.packageManager.getPackageInfo(context.packageName,0)
  return InstalledVersion(info.versionName.orEmpty(),if(android.os.Build.VERSION.SDK_INT>=28)info.longVersionCode else info.versionCode.toLong())
 }
 fun releaseSummary(markdown:String):String=markdown
  .replace(Regex("(?s)```.*?```"),"")
  .replace(Regex("!?\\[([^]]*)\\]\\([^)]+\\)"),"$1")
  .replace(Regex("(?m)^#{1,6}\\s*"),"")
  .replace("**","").replace("`","").trim().take(4000)
 private fun connect(url:String):HttpsURLConnection {
  val connection=URL(url).openConnection() as HttpsURLConnection
  connection.connectTimeout=15000;connection.readTimeout=20000
  connection.setRequestProperty("User-Agent","DroidMediaLink/"+BuildConfig.VERSION_NAME)
  connection.setRequestProperty("Accept","application/vnd.github+json")
  return connection
 }
 private fun checkViaWebRedirect(current:InstalledVersion):ReleaseAsset? {
  val head=connect("https://github.com/XHZ-Steve/DroidMediaLink/releases/latest").apply {
   requestMethod="HEAD";instanceFollowRedirects=true
  }
  val tag=try {
   if(head.responseCode !in 200..399)error("HTTP ${head.responseCode}")
   val match=Regex("^/XHZ-Steve/DroidMediaLink/releases/tag/(v?[0-9]+(?:\\.[0-9]+){0,3})$").matchEntire(head.url.path)
   match?.groupValues?.get(1)?:error("Missing release tag")
  } finally { head.disconnect() }
  if(!newer(tag,current.name))return null
  val sumConn=connect("https://github.com/XHZ-Steve/DroidMediaLink/releases/download/$tag/SHA256SUMS.txt")
  val text=try {
   if(sumConn.responseCode!=200)error("HTTP ${sumConn.responseCode}")
   sumConn.inputStream.use { it.readBytes().toString(Charsets.UTF_8) }
  } finally { sumConn.disconnect() }
  val lineRe=Regex("^([0-9a-fA-F]{64})\\s+\\*?([^\\s/\\\\]+)$")
  for(raw in text.lineSequence()) {
   val m=lineRe.matchEntire(raw.trim())?:continue
   val hex=m.groupValues[1].lowercase();val name=m.groupValues[2]
   if(name.startsWith("DroidMediaLink-")&&name.endsWith("-android-test-signed.apk"))
    return ReleaseAsset(tag,"https://github.com/XHZ-Steve/DroidMediaLink/releases/download/$tag/$name",0L,hex)
  }
  error("Missing verified APK")
 }
 suspend fun check(context:Context):ReleaseAsset?=withContext(Dispatchers.IO) {
  val current=installedVersion(context)
  val connection=connect("https://api.github.com/repos/XHZ-Steve/DroidMediaLink/releases/latest")
  try {
   val code=connection.responseCode
   if(code==404)return@withContext null
   if(code!=200)return@withContext checkViaWebRedirect(current)
   val bytes=connection.inputStream.use { input->val output=java.io.ByteArrayOutputStream();val buffer=ByteArray(8192)
    while(true){val n=input.read(buffer);if(n<0)break;require(output.size()+n<=1024*1024);output.write(buffer,0,n)};output.toByteArray() }
   val release=JSONObject(String(bytes,Charsets.UTF_8));val tag=release.getString("tag_name")
   require(Regex("v?[0-9]+(\\.[0-9]+){0,3}").matches(tag))
   if(release.optBoolean("draft")||release.optBoolean("prerelease")||!newer(tag,current.name))return@withContext null
   val assets=release.getJSONArray("assets")
   for(i in 0 until assets.length()) {
    val asset=assets.getJSONObject(i);val name=asset.getString("name");val url=asset.getString("browser_download_url");val digest=asset.optString("digest");val size=asset.optLong("size")
    if(name.startsWith("DroidMediaLink-")&&name.endsWith("-android-test-signed.apk")&&url.startsWith("https://github.com/XHZ-Steve/DroidMediaLink/releases/download/")&&Regex("sha256:[a-fA-F0-9]{64}").matches(digest)&&size in 1..160L*1024*1024)
     return@withContext ReleaseAsset(tag,url,size,digest.removePrefix("sha256:").lowercase(),releaseSummary(release.optString("body")))
   }
   error("Missing verified APK")
  } catch(_:Exception) {
   checkViaWebRedirect(current)
  } finally { connection.disconnect() }
 }
 suspend fun download(context:Context,asset:ReleaseAsset,progress:(Float)->Unit):File=withContext(Dispatchers.IO) {
  val directory=File(context.cacheDir,"updates").apply { mkdirs() }
  val partial=File(directory,"update.part");val destination=File(directory,"update.apk")
  val connection=connect(asset.url)
  try {
   val maxBytes=if(asset.size>0L)asset.size else 160L*1024*1024
   val totalForProgress=if(asset.size>0L)asset.size else connection.contentLengthLong.coerceAtLeast(0L)
   val hash=MessageDigest.getInstance("SHA-256");var count=0L;var reported=-1
   connection.inputStream.use { input->partial.outputStream().use { output->
    val buffer=ByteArray(65536)
    while(true){coroutineContext.ensureActive();val n=input.read(buffer);if(n<0)break;count+=n;require(count<=maxBytes);output.write(buffer,0,n);hash.update(buffer,0,n)
     if(totalForProgress>0L){val percent=(count*100/totalForProgress).toInt().coerceIn(0,100);if(percent!=reported){reported=percent;progress(percent/100f)}}
    }
   } }
   val sizeOk=if(asset.size>0L)count==asset.size else count in 1..maxBytes
   require(sizeOk&&hash.digest().joinToString(""){"%02x".format(it)}==asset.digest)
   @Suppress("DEPRECATION") val pkg=context.packageManager.getPackageArchiveInfo(partial.path,0)
   val current=installedVersion(context)
   @Suppress("DEPRECATION") val code=if(pkg==null)0L else if(android.os.Build.VERSION.SDK_INT>=28)pkg.longVersionCode else pkg.versionCode.toLong()
   require(pkg?.packageName==context.packageName&&canInstall(pkg.versionName.orEmpty(),code,current.name,current.code)&&compare(pkg.versionName.orEmpty(),asset.version)==0)
   if(destination.exists())check(destination.delete());check(partial.renameTo(destination));destination
  } finally { connection.disconnect();partial.delete() }
 }
}
