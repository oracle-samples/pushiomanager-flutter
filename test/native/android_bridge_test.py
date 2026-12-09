#!/usr/bin/env python3
"""Run real Android bridge method bodies against small JVM platform/SDK doubles.

Requires Python 3 and a JDK, not Flutter, Gradle, or an SDK checkout. The SDK
primitive setters and single registration-listener slot match 7.0.1 source
commit 40197dff97da2332422f5ac2d865e43c1d760dba. This is not a device test.
User identity lookup models the asynchronous publication in SDK 7.2.2.
Set R8_JAR and JAVA_HOME to also test the shipped consumer rules with R8.
"""
from pathlib import Path
import os
import re
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[2]
JAVA = ROOT / "android/src/main/java/com/pushio/manager/flutter"


def method(source, name):
    match = re.search(r"^    (?:private|public|static) [^\n]*?\b" + name
                      + r"\([^)]*\)\s*(?:throws [^\n{]+)?\{", source, re.M)
    if not match:
        return ""
    end, depth = source.index("{", match.start()) + 1, 1
    while depth:
        depth += (source[end] == "{") - (source[end] == "}")
        end += 1
    return source[match.start():end]


SUPPORT = r'''
import java.util.*;
@interface NonNull {}
class Looper { static Looper getMainLooper(){ return new Looper(); } }
class SystemClock {static long now;static long uptimeMillis(){return now;}}
class Handler {
    final Queue<Runnable> queue = new ArrayDeque<>();
    final Map<Runnable,Long> delayed = new LinkedHashMap<>();
    Handler(Looper l) {} boolean post(Runnable r){ return queue.add(r); }
    boolean postDelayed(Runnable r,long ms){delayed.put(r,SystemClock.now+ms);return true;}
    void removeCallbacks(Runnable r){queue.removeIf(value->value==r);delayed.remove(r);}
    void advanceTime(long ms){
        SystemClock.now+=ms;
        Iterator<Map.Entry<Runnable,Long>> it=delayed.entrySet().iterator();
        while(it.hasNext()){Map.Entry<Runnable,Long> entry=it.next();if(entry.getValue()<=SystemClock.now){queue.add(entry.getKey());it.remove();}}
        drain();
    }
    void drain(){ while(!queue.isEmpty()) queue.remove().run(); }
}
class Intent {
    String action; Uri data;
    Intent(){} Intent(String a,String u){action=a;data=new Uri(u);}
    String getAction(){return action;} Uri getData(){return data;} String getDataString(){return data==null?null:data.value;}
}
class Uri { final String value; Uri(String s){value=s;} String getHost(){return java.net.URI.create(value).getHost();} }
class Activity { static final int MODE_PRIVATE=0; }
class Context {
    SharedPreferences getSharedPreferences(String s,int i){return new SharedPreferences();}
    ClassLoader getClassLoader(){return new ClassLoader(getClass().getClassLoader()){
        protected Class<?> loadClass(String name,boolean resolve)throws ClassNotFoundException{
            if(!OptionalLocation.available&&name.equals("com.oracle.cx.mobile.location.OracleCXLocationManager"))throw new ClassNotFoundException(name);
            return super.loadClass(name,resolve);
        }
    };}
}
class SharedPreferences {
    final Map<String,Boolean> values=new HashMap<>();
    boolean getBoolean(String key,boolean fallback){return values.getOrDefault(key,fallback);}
    SharedPreferences edit(){return this;} SharedPreferences putBoolean(String key,boolean value){values.put(key,value);return this;}
    boolean commit(){return true;}
}
class FlutterPluginBinding { Context getApplicationContext(){return new Context();} Object getBinaryMessenger(){return this;} }
class MethodCall {
    final String method; final Object arguments;
    MethodCall(String m,Object a){method=m;arguments=a;}
    @SuppressWarnings("unchecked") <T>T arguments(){return (T)arguments;}
    @SuppressWarnings("unchecked") <T>T argument(String k){return (T)((Map<?,?>)arguments).get(k);}
    boolean hasArgument(String k){return arguments instanceof Map && ((Map<?,?>)arguments).containsKey(k);}
}
interface Result {void success(Object o);void error(String c,String m,Object d);void notImplemented();}
class Reply implements Result {
    int successes,errors,missing; String code,message; Object value,details;Runnable onSuccess;
    public void success(Object o){successes++;value=o;if(onSuccess!=null)onSuccess.run();} public void error(String c,String m,Object d){errors++;code=c;message=m;details=d;}
    public void notImplemented(){missing++;}
    int count(){return successes+errors+missing;}
}
class MethodChannel {
    final List<Object> payloads=new ArrayList<>(); final List<String> methods=new ArrayList<>();
    MethodChannel(Object b,String n){} void setMethodCallHandler(Object o){}
    void invokeMethod(String method,Object payload){methods.add(method);payloads.add(payload);}
}
interface PushIOListener {void onPushIOSuccess();void onPushIOError(String s);}
interface PIOMessageCenterUpdateListener {default void onUpdate(List<String> s) {}}
interface PIORsysIAMHyperlinkListener {void onSuccess(String r,String d,String w);void onFailure(String r,String e);}
interface PIODeepLinkListener {void onDeepLinkReceived(String d,String w);}
interface PIOMCRichContentListener {void onSuccess(String id,String content);void onFailure(String id,PIOMCMessageError error);}
class PIOMCMessageError {String getErrorMessage(){return "fetch failed";}String getErrorDescription(){return "synthetic transport failure";}}
interface PIOMCMessageListener {void onSuccess(String center,List<PIOMCMessage> messages);void onFailure(String center,PIOMCMessageError error);}
class PIOMCMessageException extends Exception {}
class PIOMCMessage {
    boolean read;String readAt;
    public boolean isRead(){return read;}
    public String getReadTimestamp(){return readAt;}
    final String id;PIOMCMessage(String id){this.id=id;}String getId(){return id;}
    String getSubject(){return null;}String getMessage(){return null;}String getIconUrl(){return null;}
    String getMessageCenterName(){return "Primary";}String getDeeplinkUrl(){return null;}String getRichMessageUrl(){return null;}
    Date getSentTimestamp(){return null;}Date getExpiryTimestamp(){return null;}Map<String,String> getCustomKeyValue(){return null;}
}
class PIOMCRichContentException extends Exception {PIOMCRichContentException(String s){super(s);}}
interface PIOConversionListener {void onSuccess();void onFailure(Exception e);}
interface PIORegionCompletionListener {void onRegionReported(String id,PIORegionEventType type,PIORegionException error);}
class PIORegionException extends Exception {String getErrorMessage(){return "Invalid region";} String getErrorDescription(){return "Region must not be null";}}
class ValidationException extends Exception {}
class OptionalLocation {static boolean available=true;}
class Application extends Context {}
class ORAEventMeta {ORAEventMeta(String path,String description,String type,Map<String,String> parameters){}}
class ORAProduct {final String type;ORAProduct(String t,String id,String sku,String name,String category,String brand,int units,double total){type=t;}}
class ORAProductMeta {final String type;ORAProductMeta(String t,String[] totals,String[] units,String[] ids,String[] skus,String[] names,String[] categories,String[] brands){type=t;}}
class ORAVideoMeta {static class ORAVideoMetaBuilder {
    ORAVideoMetaBuilder(String name,String type){}
    ORAVideoMetaBuilder clipTitle(String value){return this;}
    ORAVideoMetaBuilder clipDurationInSeconds(String value){return this;}
    ORAVideoMetaBuilder clipDurationInMinutes(String value){return this;}
    ORAVideoMetaBuilder clipCurrentDurationInSeconds(String value){return this;}
    ORAVideoMetaBuilder clipCurrentDurationInMinutes(String value){return this;}
    ORAVideoMetaBuilder clipPercentage(String value){return this;}
    ORAVideoMetaBuilder clipExtension(String value){return this;}
    ORAVideoMetaBuilder clipProvider(String value){return this;}
    ORAVideoMetaBuilder clipSource(String value){return this;}
    ORAVideoMetaBuilder clipVolume(String value){return this;}
    ORAVideoMetaBuilder playerResolution(String value){return this;}
    ORAVideoMetaBuilder clipResolution(String value){return this;}
    ORAVideoMetaBuilder clipScreenMode(String value){return this;}
    ORAVideoMetaBuilder clipDurationBasedOnBins(String value){return this;}
    ORAVideoMeta build(){return new ORAVideoMeta();}
}}

class ORAEventMap {final Map<String,String> values=new HashMap<>();void put(String k,String v){values.put(k,v);}}
class RacingEventMap extends HashMap<String,String> {
    final java.util.concurrent.CountDownLatch copying=new java.util.concurrent.CountDownLatch(1);
    final java.util.concurrent.CountDownLatch mutated=new java.util.concurrent.CountDownLatch(1);
    volatile boolean race=true,alwaysRace;int copies;
    RacingEventMap(){put("event","accepted");}
    public Set<Map.Entry<String,String>> entrySet(){
        copies++;
        if(alwaysRace){copying.countDown();throw new ConcurrentModificationException();}
        Set<Map.Entry<String,String>> entries=super.entrySet();
        if(!race)return entries;
        race=false;
        return new AbstractSet<Map.Entry<String,String>>() {
            public int size(){return entries.size();}
            public Iterator<Map.Entry<String,String>> iterator(){
                Iterator<Map.Entry<String,String>> iterator=entries.iterator();
                return new Iterator<Map.Entry<String,String>>() {
                    public boolean hasNext(){return iterator.hasNext();}
                    public Map.Entry<String,String> next(){
                        copying.countDown();
                        try{if(!mutated.await(5,java.util.concurrent.TimeUnit.SECONDS))throw new AssertionError("SDK mutation timed out");}
                        catch(InterruptedException e){Thread.currentThread().interrupt();throw new AssertionError(e);}
                        return iterator.next();
                    }
                };
            }
        };
    }
}
class ORABaseDataCollector {
    static final ORABaseDataCollector instance=new ORABaseDataCollector();
    static ORABaseDataCollector getInstance(){return instance;} static void setApplication(Application a){}
    volatile Map<String,String> event;volatile int submissions;volatile Thread submitThread;boolean fail;
    Map<String,String> triggerEvent(ORAEventMap e){if(fail)throw new IllegalArgumentException("SDK rejected event");submissions++;submitThread=Thread.currentThread();return event;}
    Map<String,String> triggerEventImmediately(ORAEventMap e){return triggerEvent(e);}
    void scheduleSend(){}void scheduleSendAll(){}void pauseEventTransmission(){}void resumeEventTransmission(){}
    boolean isRunning(){return true;}String getSettingValue(String key){return null;}
    boolean setSetting(String key,String value,boolean persist){return true;}
    int getEventsCount(){return submissions;}void setSDKEnabled(boolean enabled){}boolean isSDKEnabled(){return true;}
    boolean isAppInForeground(){return true;}boolean isTaskQueueSuspended(){return false;}
}
class ORADataCollector {
    static ORAEventMeta lastMeta;static ORAVideoMeta lastVideo;
    Map<String,String> video(ORAEventMeta meta,ORAVideoMeta video){lastMeta=meta;lastVideo=video;return ORABaseDataCollector.instance.triggerEvent(new ORAEventMap());}
    Map<String,String> triggerProductEvent(ORAProduct product,Map<String,String> params){return ORABaseDataCollector.instance.triggerEvent(new ORAEventMap());}
    Map<String,String> triggerProductEvent(ORAEventMeta meta,String group,ORAProductMeta product){return ORABaseDataCollector.instance.triggerEvent(new ORAEventMap());}
    Map<String,String> triggerCartEvent(List<ORAProduct> products,String invoice,Map<String,String> params){return ORABaseDataCollector.instance.triggerEvent(new ORAEventMap());}
    Map<String,String> triggerVideoLoadEvent(ORAEventMeta meta,ORAVideoMeta video){return video(meta,video);}
    Map<String,String> triggerVideoLoadMetaEvent(ORAEventMeta meta,ORAVideoMeta video){return video(meta,video);}
    Map<String,String> triggerVideoPlayEvent(ORAEventMeta meta,ORAVideoMeta video){return video(meta,video);}
    Map<String,String> triggerVideoResumeEvent(ORAEventMeta meta,ORAVideoMeta video){return video(meta,video);}
    Map<String,String> triggerVideoPauseEvent(ORAEventMeta meta,ORAVideoMeta video){return video(meta,video);}
    Map<String,String> triggerVideoSeekEvent(ORAEventMeta meta,ORAVideoMeta video){return video(meta,video);}
    Map<String,String> triggerVideoCompletionEvent(ORAEventMeta meta,ORAVideoMeta video){return video(meta,video);}
    Map<String,String> triggerVideoVolumeChangeEvent(ORAEventMeta meta,ORAVideoMeta video){return video(meta,video);}
    Map<String,String> triggerVideoQuartileEvent(ORAEventMeta meta,ORAVideoMeta video){return video(meta,video);}
    Map<String,String> triggerVideoBeaconEvent(ORAEventMeta meta,ORAVideoMeta video){return video(meta,video);}
    Map<String,String> triggerVideoErrorEvent(ORAEventMeta meta,ORAVideoMeta video){return video(meta,video);}

    static ORADataCollector getInstance(){return new ORADataCollector();}static void setApplication(Application a){}
    Map<String,String> triggerEvent(String name,Map<String,String> values){return ORABaseDataCollector.instance.triggerEvent(new ORAEventMap());}
    Map<String,String> triggerEventImmediately(ORAEventMap event){return ORABaseDataCollector.instance.triggerEventImmediately(event);}
}
class PushIOManager {
    static PushIOManager instance=new PushIOManager(); static PushIOManager getInstance(Context c){return instance;}
    static String getLibVersion(){return "fixture";}
    boolean excluded,failReference; String activeReference,referenceUser; List<String> references;int referenceRemovals;
    boolean readTracking,videoAutoPlay,videoAutoDismiss,lastStatus;
    String trackedId,countCenter;
    com.pushio.manager.PIOMCMessageStatusListener statusListener;
    com.pushio.manager.PushIOManager.UnreadMessageCountCallback countCallback;
    // OPTIONAL_REFERENCE_METHODS_BEGIN
    public void excludeUserIdFromUBI(boolean value){excluded=value;}
    public boolean getExcludeUserIdFromUBI(){return excluded;}
    public void setReferences(List<String> values,String user){references=values;referenceUser=user;}
    public void setReference(String value,String user){if(failReference)throw new IllegalStateException("native reference failure");references=List.of(value);referenceUser=user;}
    public void removeReference(String value){referenceRemovals++;if(value.equals(activeReference))activeReference=null;}
    public void removeAllReferences(){referenceRemovals++;references=null;activeReference=null;}
    public void setCurrentActiveReference(String value){activeReference=value;}
    public String getCurrentActiveReference(){return activeReference;}
    public void setMCMessageReadStatusEnabled(boolean enabled){readTracking=enabled;}
    public boolean isMCMessageReadStatusEnabled(){return readTracking;}
    public void setIAMVideoAutoPlay(boolean enabled){videoAutoPlay=enabled;}
    public boolean isIAMVideoAutoPlayEnabled(){return videoAutoPlay;}
    public void setIAMVideoAutoDismiss(boolean enabled){videoAutoDismiss=enabled;}
    public boolean isIAMVideoAutoDismissEnabled(){return videoAutoDismiss;}
    public void trackMessageCenterMessageStatus(String id,boolean status,com.pushio.manager.PIOMCMessageStatusListener listener){
        trackedId=id;lastStatus=status;statusListener=listener;
    }
    public void getMessageCenterUnreadCount(String center,com.pushio.manager.PushIOManager.UnreadMessageCountCallback callback){
        countCenter=center;countCallback=callback;
    }
    // OPTIONAL_REFERENCE_METHODS_END
    String registeredUserId="previous-user",submittedUserId;
    boolean synchronousUserRegistration;
    void registerUserId(String value){submittedUserId=value;if(synchronousUserRegistration)registeredUserId=value;}
    String getRegisteredUserId(){return registeredUserId;}
    final Map<String,List<PIOMCMessage>> inbox=new HashMap<>();
    void fetchMessagesForMessageCenter(String center,PIOMCMessageListener listener)throws PIOMCMessageException {
        listener.onSuccess(center,inbox.getOrDefault(registeredUserId,Collections.emptyList()));
    }
    PushIOListener listener; PIORsysIAMHyperlinkListener iam; PIODeepLinkListener email;
    final List<PIOMessageCenterUpdateListener> updates=new ArrayList<>(); int removals,buttons,registrations,conversions,regions;
    final List<PIORsysIAMHyperlinkListener> iamListeners=new ArrayList<>();
    boolean throwRegistration,preferenceSaved; String buttonJson; PIOConversionEvent conversion;
    boolean categorySaved=true; int categories; PIOInteractiveNotificationCategory category;
    final Map<String,PIOMCRichContentListener> richListeners=new HashMap<>();
    int richFetches,bannerCalls,bannerHeight=150; boolean throwRich,throwRichRuntime,bannerSaved=true;
    void fetchRichContentForMessage(String id,PIOMCRichContentListener listener)throws PIOMCRichContentException {
        if(throwRich)throw new PIOMCRichContentException("synthetic validation failure");
        if(throwRichRuntime)throw new IllegalStateException("synthetic runtime failure");
        richFetches++;richListeners.put(id,listener);
    }
    boolean setInAppMessageBannerHeight(int height){bannerCalls++;if(!bannerSaved||height<100||height>200)return false;bannerHeight=height;return true;}
    boolean setPreference(String key,boolean value)throws ValidationException{return preferenceSaved;}
    void registerPushIOListener(PushIOListener l){listener=l;}
    void registerApp(boolean location){registrations++;if(throwRegistration)throw new IllegalStateException("registration failed");}
    void registerApp(boolean push,boolean location){registerApp(location);}
    void addMessageCenterUpdateListener(PIOMessageCenterUpdateListener l){if(!updates.contains(l))updates.add(l);}
    // Simulate 7.0.1's broken remove to verify detached callbacks remain harmless.
    void removeMessageCenterUpdateListener(PIOMessageCenterUpdateListener l){removals++;}
    void setInAppMessageCloseButton(Activity a,Button b){buttons++;}
    void setExecuteRsysWebUrl(boolean b,PIORsysIAMHyperlinkListener l){if(b&&!iamListeners.contains(l))iamListeners.add(l);iam=l;}
    void trackEmailConversion(Intent i,PIODeepLinkListener l){email=l;}
    void trackConversionEvent(PIOConversionEvent c,PIOConversionListener l){conversions++;conversion=c;l.onSuccess();}
    boolean addInteractiveNotificationCategory(PIOInteractiveNotificationCategory c){categories++;category=c;return categorySaved&&c!=null&&!c.buttons.isEmpty();}
    void region(PIORegion r,PIORegionEventType t,PIORegionCompletionListener l){regions++;if(r!=null)throw new AssertionError("Expected SDK null-region validation");l.onRegionReported(null,t,new PIORegionException());}
    void onGeoRegionEntered(PIOGeoRegion r,PIORegionCompletionListener l){region(r,PIORegionEventType.GEOFENCE_ENTRY,l);}
    void onGeoRegionExited(PIOGeoRegion r,PIORegionCompletionListener l){region(r,PIORegionEventType.GEOFENCE_EXIT,l);}
    void onBeaconRegionEntered(PIOBeaconRegion r,PIORegionCompletionListener l){region(r,PIORegionEventType.BEACON_ENTRY,l);}
    void onBeaconRegionExited(PIOBeaconRegion r,PIORegionCompletionListener l){region(r,PIORegionEventType.BEACON_EXIT,l);}
}
class PIOLogger {static void v(String s){}}
class TextUtils {
    static boolean isEmpty(CharSequence s){return s==null||s.length()==0;}
    static String join(CharSequence sep,Iterable<?> values){StringJoiner j=new StringJoiner(sep);for(Object v:values)j.add(String.valueOf(v));return j.toString();}
}
enum PIORegionEventType {GEOFENCE_ENTRY,GEOFENCE_EXIT,BEACON_ENTRY,BEACON_EXIT}
class PIORegion {
    int dwellTime,numericSets;
    void setRegionEventType(PIORegionEventType t){} void setZoneName(String s){} void setZoneId(String s){} void setSource(String s){}
    void setDwellTime(int n){dwellTime=n;numericSets++;} void setExtra(Map<String,String> m){}
}
class PIOGeoRegion extends PIORegion {
    double bearing,speed; void setGeofenceId(String s){} void setGeofenceName(String s){}
    void setDeviceBearing(double n){bearing=n;numericSets++;} void setDeviceSpeed(double n){speed=n;numericSets++;}
}
class PIOBeaconRegion extends PIORegion {
    int major,minor; void setBeaconId(String s){} void setBeaconName(String s){} void setBeaconTag(String s){}
    void setBeaconProximity(String s){} void setiBeaconUUID(String s){} void setEddyStoneID1(String s){} void setEddyStoneID2(String s){}
    void setiBeaconMajor(int n){major=n;numericSets++;} void setiBeaconMinor(int n){minor=n;numericSets++;}
}
class PIOConversionEvent {
    double amount; int quantity,type; String orderId;
    void setConversionType(int n){type=n;} void setOrderId(String s){orderId=s;}
    void setOrderAmount(double n){amount=n;} void setOrderQuantity(int n){quantity=n;}
    void setProperties(Map<String,String> m){}
}
class PIOInteractiveNotificationButton {
    String id,action,label;
    void setId(String s){id=s;} void setAction(String s){action=s;} void setLabel(String s){label=s;}
}
class PIOInteractiveNotificationCategory {
    String category; final List<PIOInteractiveNotificationButton> buttons=new ArrayList<>();
    void setCategory(String s){category=s;} void addInteractiveNotificationButton(PIOInteractiveNotificationButton b){buttons.add(b);}
}
// JSON and views are platform doubles; parser/graphics behavior is not certified here.
class JSONObject {
    static final Map<String,Map<?,?>> encoded=new HashMap<>(); final Map<?,?> values;
    JSONObject(Map<?,?> m){values=m;} JSONObject(String s){values=encoded.get(s);if(values==null)throw new IllegalArgumentException("Unknown JSON");}
    public String toString(){StringJoiner j=new StringJoiner(",","{","}");for(Map.Entry<?,?> e:values.entrySet())j.add("\""+e.getKey()+"\":"+(e.getValue() instanceof String?"\""+e.getValue()+"\"":e.getValue()));String s=j.toString();encoded.put(s,values);return s;}
    String optString(String k){Object v=values.get(k);return v==null?"":v.toString();}
    double optDouble(String k){return optDouble(k,Double.NaN);}
    double optDouble(String k,double fallback){Object v=values.get(k);return v instanceof Number?((Number)v).doubleValue():fallback;}
}
class Typeface {static final int BOLD=1;}
class Gravity {static final int CENTER=1;}
class Color {static int parseColor(String s){return 0;}}
class DisplayMetrics {float density=1;}
class Resources {int getIdentifier(String a,String b,String c){return 0;} DisplayMetrics getDisplayMetrics(){return new DisplayMetrics();}}
class Button {
    static Button last; RelativeLayout.LayoutParams dimensions;
    Button(Activity a){last=this;} void setText(String s){} void setTextSize(float n){} void setTypeface(Object o,int n){}
    void setPadding(int a,int b,int c,int d){} void setGravity(int n){} void setTextColor(int n){}
    void setBackgroundColor(int n){} void setBackgroundResource(int n){} void setLayoutParams(RelativeLayout.LayoutParams p){dimensions=p;}
}
class RelativeLayout {static class LayoutParams {final int width,height;LayoutParams(int w,int h){width=w;height=h;}}}
'''

CHECKS = r'''
import java.util.*;
import java.lang.ref.WeakReference;
public class AndroidBridgeTest {
    static int checks;
    static void check(boolean ok,String message){checks++;if(!ok)throw new AssertionError(message);}
    static Reply call(PushIOManagerFlutterPlugin p,String method,Object args){Reply r=new Reply();p.onMethodCall(new MethodCall(method,args),r);return r;}
    static PushIOManagerFlutterPlugin attached(){PushIOManager.instance=new PushIOManager();PushIOManagerFlutterPlugin p=new PushIOManagerFlutterPlugin();p.onAttachedToEngine(new FlutterPluginBinding());p.mActivity=new Activity();return p;}
    static Map<String,Object> region(String kind){Map<String,Object> m=new HashMap<>();m.put(kind+"Id","id");m.put(kind+"Name","name");return m;}
    static List<WeakReference<?>> detachedEngine(){
        PushIOManagerFlutterPlugin p=new PushIOManagerFlutterPlugin();p.onAttachedToEngine(new FlutterPluginBinding());
        List<WeakReference<?>> refs=List.of(new WeakReference<>(p),new WeakReference<>(p.channel));
        p.onDetachedFromEngine(new FlutterPluginBinding());return refs;
    }
    static Reply collectorReply(PushIOManagerFlutterPlugin p,String name,Object args)throws Exception {
        Reply r=call(p,name,args);p.coreCollectorExecutor.submit(()->{}).get(5,java.util.concurrent.TimeUnit.SECONDS);p.mUIThreadHandler.drain();return r;
    }
    static void requiredEventInputs()throws Exception {
        PushIOManagerFlutterPlugin p=attached();ORABaseDataCollector sdk=ORABaseDataCollector.instance;
        sdk.event=Map.of("accepted","true");
        for(String name:new String[]{"Load","LoadMeta","Play","Resume","Pause","Seek","Completion","VolumeChange","Quartile","Beacon","Error"}){
            String operation="analyticsTriggerVideo"+name+"Event";
            for(Object video:new Object[]{null,"invalid"}){
                Map<String,Object> args=new HashMap<>();args.put("videoMeta",video);int before=sdk.submissions;
                Reply r=collectorReply(p,operation,args);
                check(r.count()==1&&"IllegalArgumentException".equals(r.code)&&sdk.submissions==before,"invalid video metadata rejected before SDK: "+name);
            }
            Reply r=collectorReply(p,operation,Map.of("videoMeta",Map.of("clipName","qa","clipType","video")));
            check(r.count()==1&&r.successes==1&&ORADataCollector.lastVideo!=null&&ORADataCollector.lastMeta==null,"video metadata accepted with null eventMeta: "+name);
        }
        for(Object type:new Object[]{null,1,"v"}){
            Map<String,Object> product=new HashMap<>();product.put("type",type);product.put("units",1);product.put("subTotal",2.5);
            Map<String,Object> metadata=new HashMap<>();metadata.put("type",type);
            Object[][] operations={{"analyticsTriggerProductEvent",Map.of("product",product)},
                {"analyticsTriggerProductEventWithMeta",Map.of("productMeta",metadata)},
                {"analyticsTriggerCartEvent",Map.of("products",List.of(product))}};
            for(Object[] operation:operations){
                int before=sdk.submissions;Reply r=collectorReply(p,(String)operation[0],operation[1]);
                check(r.count()==1&&(type instanceof String?r.successes==1:sdk.submissions==before&&"IllegalArgumentException".equals(r.code)),"product type validated: "+operation[0]);
            }
        }
        check(PushIOManagerFlutterPlugin.analyticsProduct(Map.of("type","v","units",1,"subTotal",2.5)).type.equals("v"),"product type preserved");
        check(PushIOManagerFlutterPlugin.analyticsProductMeta(Map.of("type","v")).type.equals("v"),"product metadata type preserved");
        p.onDetachedFromEngine(new FlutterPluginBinding());
    }
    static void collectorCopies()throws Exception {
        ORABaseDataCollector sdk=ORABaseDataCollector.instance;
        for(String operation:new String[]{"coreCollectorTriggerEvent","coreCollectorTriggerEventImmediately","analyticsTriggerEvent","analyticsTriggerEventImmediately"}){
            PushIOManagerFlutterPlugin p=attached();RacingEventMap live=new RacingEventMap();sdk.event=live;int before=sdk.submissions;
            Thread writer=new Thread(()->{
                try{if(!live.copying.await(5,java.util.concurrent.TimeUnit.SECONDS))throw new AssertionError("copy did not start");live.put("client_info","native");}
                catch(InterruptedException e){throw new AssertionError(e);}finally{live.mutated.countDown();}
            });writer.start();
            Reply reply=call(p,operation,Map.of("event",Map.of("key","value"),"eventName","qa"));
            p.coreCollectorExecutor.submit(()->{}).get(5,java.util.concurrent.TimeUnit.SECONDS);writer.join();
            check(reply.count()==0,"collector completion waits for UI handler");p.mUIThreadHandler.drain();
            check(reply.count()==1&&reply.successes==1,"racing copy eventually succeeds: "+operation);
            check(live.copies>=2&&sdk.submissions==before+1,"only map copy is retried, never event submission");
            check(sdk.submitThread!=Thread.currentThread(),"event and copy execute on background worker");
            check("native".equals(((Map<?,?>)reply.value).get("client_info")),"copied native fields returned");
            live.put("later","worker");check(!((Map<?,?>)reply.value).containsKey("later"),"result detached from live native map");
            p.onDetachedFromEngine(new FlutterPluginBinding());
        }
        PushIOManagerFlutterPlugin p=attached();RacingEventMap live=new RacingEventMap();live.alwaysRace=true;sdk.event=live;
        Reply detached=call(p,"analyticsTriggerEvent",Map.of("eventName","qa"));
        check(live.copying.await(5,java.util.concurrent.TimeUnit.SECONDS),"retry starts before detach");
        p.onDetachedFromEngine(new FlutterPluginBinding());
        check(p.coreCollectorExecutor.awaitTermination(5,java.util.concurrent.TimeUnit.SECONDS),"detach stops a persistently failing copy");
        p.mUIThreadHandler.drain();check(detached.count()==1&&"engine_detached".equals(detached.code),"detach completes once without late callback");
        p=attached();live=new RacingEventMap();live.alwaysRace=true;sdk.event=live;
        Reply interrupted=call(p,"coreCollectorTriggerEvent",Map.of("event",Map.of("key","value")));
        check(live.copying.await(5,java.util.concurrent.TimeUnit.SECONDS),"retry starts before interrupt");
        p.coreCollectorExecutor.shutdownNow();check(p.coreCollectorExecutor.awaitTermination(5,java.util.concurrent.TimeUnit.SECONDS),"interruption stops copy retry");
        p.mUIThreadHandler.drain();check(interrupted.count()==1&&"InterruptedException".equals(interrupted.code),"interruption is propagated");
        p.onDetachedFromEngine(new FlutterPluginBinding());
        p=attached();sdk.fail=true;int before=sdk.submissions;
        Reply rejected=call(p,"analyticsTriggerEvent",Map.of("eventName","qa"));
        p.coreCollectorExecutor.submit(()->{}).get(5,java.util.concurrent.TimeUnit.SECONDS);p.mUIThreadHandler.drain();
        check(rejected.count()==1&&"IllegalArgumentException".equals(rejected.code)&&sdk.submissions==before,"native rejection is not retried");
        sdk.fail=false;sdk.event=null;
        Reply empty=call(p,"analyticsTriggerEvent",Map.of("eventName","qa"));
        p.coreCollectorExecutor.submit(()->{}).get(5,java.util.concurrent.TimeUnit.SECONDS);p.mUIThreadHandler.drain();
        check(empty.count()==1&&empty.successes==1&&empty.value==null,"analytics null return preserved");
        p.onDetachedFromEngine(new FlutterPluginBinding());
    }
    static void references() {
        PushIOManagerFlutterPlugin p=attached();PushIOManager sdk=PushIOManager.instance;
        Reply r=call(p,"getLibVersion",null);
        check(r.successes==1&&"fixture".equals(r.value),"existing API remains available");
        Object[][] operations={{"excludeUserIdFromUBI",true},{"getExcludeUserIdFromUBI",null},
            {"setReferences",Map.of("references",List.of("one","two"),"userId","user-B")},
            {"setReference",Map.of("reference","one","userId","user-A")},
            {"removeReference","one"},{"removeAllReferences",null},
            {"setCurrentActiveReference","two"},{"getCurrentActiveReference",null}};
        boolean available=Boolean.getBoolean("references.available");
        for(Object[] operation:operations){
            r=call(p,(String)operation[0],operation[1]);
            check(r.count()==1&&(available?r.successes==1:"unsupported_operation".equals(r.code)),"optional API completes exactly once: "+operation[0]);
        }
        if(available){
            call(p,"setReferences",operations[2][1]);
            check(sdk.references.equals(List.of("one","two"))&&"user-B".equals(sdk.referenceUser),"reference list and explicit user preserved");
            call(p,"setReference",operations[3][1]);
            check(sdk.references.equals(List.of("one"))&&"user-A".equals(sdk.referenceUser),"single reference and explicit user preserved");
            call(p,"setCurrentActiveReference","one");r=call(p,"getCurrentActiveReference",null);
            check("one".equals(r.value),"active reference returned");
            call(p,"removeReference","one");r=call(p,"getCurrentActiveReference",null);
            check(r.successes==1&&r.value==null,"null active reference preserved");
            r=call(p,"getExcludeUserIdFromUBI",null);check(Boolean.TRUE.equals(r.value),"exclusion getter returns true");
            call(p,"excludeUserIdFromUBI",false);r=call(p,"getExcludeUserIdFromUBI",null);
            check(Boolean.FALSE.equals(r.value),"exclusion getter returns false");
            sdk.failReference=true;r=call(p,"setReference",operations[3][1]);
            check(r.count()==1&&"IllegalStateException".equals(r.code),"native exception cause is not reported as unsupported");
            for(Object[] operation:new Object[][]{{"excludeUserIdFromUBI","true"},
                {"setReferences",Map.of("references",List.of(1),"userId","user")},
                {"setReference",Map.of("reference","one","userId",1)},
                {"removeReference",1},{"setCurrentActiveReference",null}}){
                r=call(p,(String)operation[0],operation[1]);
                check(r.count()==1&&"IllegalArgumentException".equals(r.code),"invalid reference argument rejected: "+operation[0]);
            }
        }
        p.onDetachedFromEngine(new FlutterPluginBinding());
    }
    static void messageControls() {
        PushIOManagerFlutterPlugin plugin = attached();
        PushIOManager sdk = PushIOManager.instance;
        boolean available = Boolean.getBoolean("references.available");
        String[][] settings = {
            {"setMCMessageReadStatusEnabled", "isMCMessageReadStatusEnabled"},
            {"setInAppMessageVideoAutoPlay", "getInAppMessageVideoAutoPlayStatus"},
            {"setInAppMessageVideoAutoDismiss", "getInAppMessageVideoAutoDismissStatus"}
        };
        for (String[] setting : settings) {
            for (boolean enabled : new boolean[]{true, false}) {
                Reply write = call(plugin, setting[0], enabled);
                Reply read = call(plugin, setting[1], null);
                check(write.count() == 1 && read.count() == 1, "setting replies once: " + setting[0]);
                if (available) {
                    check(write.successes == 1 && write.value == null && Boolean.valueOf(enabled).equals(read.value),
                            "setting gets native value: " + setting[0]);
                } else {
                    check("unsupported_operation".equals(write.code) && "unsupported_operation".equals(read.code),
                            "older SDK reports unavailable: " + setting[0]);
                }
            }
            check("invalid_argument".equals(call(plugin, setting[0], "true").code), "setting rejects non-Boolean");
        }
        PIOMCMessage msg = new PIOMCMessage("m");
        for (boolean read : new boolean[]{false, true}) {
            msg.read = read;
            msg.readAt = read ? "2026-12-01T23:15:01Z" : null;
            Map<String,Object> payload = PIOUtils.messageCenterMessagesAsList(List.of(msg)).get(0);
            check("m".equals(payload.get("messageID")), "older fields survive read-status serialization");
            if (available) {
                check((read ? "R" : "U").equals(payload.get("readStatus"))
                        && Objects.equals(msg.readAt, payload.get("readStatusTimestamp")), "read status and timestamp");
            } else {
                check(!payload.containsKey("readStatus") && !payload.containsKey("readStatusTimestamp"),
                        "older SDK omits unavailable read status");
            }
        }
        check("invalid_argument".equals(call(plugin,"getMessageCenterUnreadCount"," ").code), "empty center rejected");
        check("invalid_argument".equals(call(plugin,"trackMessageCenterMessageStatus",Map.of("messageID","m","status","R")).code),
                "non-Boolean read status rejected");
        Map<String,Object> mutation = Map.of("messageID", "m", "status", false);
        Reply status = call(plugin, "trackMessageCenterMessageStatus", mutation);
        Reply count = call(plugin, "getMessageCenterUnreadCount", "Primary");
        if (!available) {
            check("unsupported_operation".equals(status.code) && "unsupported_operation".equals(count.code),
                    "older SDK completes optional Message Center calls");
            plugin.onDetachedFromEngine(new FlutterPluginBinding());
            return;
        }
        check("feature_disabled".equals(status.code) && sdk.statusListener == null, "disabled tracking replies before native call");
        check(count.count() == 0 && "Primary".equals(sdk.countCenter), "count waits for named center");
        sdk.countCallback.onUnreadCount(3);
        sdk.countCallback.onUnreadCount(-1);
        plugin.mUIThreadHandler.drain();
        check(count.count() == 1 && Integer.valueOf(3).equals(count.value), "first count completes once");
        count = call(plugin, "getMessageCenterUnreadCount", "Primary");
        sdk.countCallback.onUnreadCount(0);
        plugin.mUIThreadHandler.drain();
        check(count.count() == 1 && Integer.valueOf(0).equals(count.value), "zero is a valid count");
        count = call(plugin, "getMessageCenterUnreadCount", "Primary");
        sdk.countCallback.onUnreadCount(-1);
        plugin.mUIThreadHandler.drain();
        check(count.count() == 1 && "unread_count_error".equals(count.code), "negative native sentinel is an error");
        count = call(plugin, "getMessageCenterUnreadCount", "Primary");
        plugin.mUIThreadHandler.advanceTime(30_000);
        sdk.countCallback.onUnreadCount(12);
        plugin.mUIThreadHandler.drain();
        check(count.count() == 1 && "callback_timeout".equals(count.code), "missing DB callback terminates once");
        call(plugin, "setMCMessageReadStatusEnabled", true);
        status = call(plugin, "trackMessageCenterMessageStatus", mutation);
        check(status.count() == 0 && "m".equals(sdk.trackedId) && !sdk.lastStatus, "unread update waits for native acknowledgment");
        com.pushio.manager.PIOMCMessageStatusListener first = sdk.statusListener;
        PushIOManagerFlutterPlugin second = new PushIOManagerFlutterPlugin();
        second.onAttachedToEngine(new FlutterPluginBinding());
        Reply overlap = call(second, "trackMessageCenterMessageStatus", mutation);
        check(overlap.count() == 1 && "message_status_in_progress".equals(overlap.code) && first == sdk.statusListener,
                "concurrent engine cannot overwrite the same SDK listener slot");
        first.onSuccess();
        first.onFailure("m", "late failure");
        plugin.mUIThreadHandler.drain();
        check(status.count() == 1 && status.successes == 1, "status acknowledgment completes once");
        status = call(plugin, "trackMessageCenterMessageStatus", Map.of("messageID","m","status",true));
        check(sdk.lastStatus && sdk.statusListener != first, "read update can follow acknowledgment");
        sdk.statusListener.onFailure("m", "server declined");
        plugin.mUIThreadHandler.drain();
        check(status.count() == 1 && "message_status_error".equals(status.code)
                && "server declined".equals(status.message) && "m".equals(status.details), "native error message and ID preserved");
        status = call(plugin, "trackMessageCenterMessageStatus", mutation);
        plugin.mUIThreadHandler.advanceTime(60_000);
        check("callback_timeout".equals(status.code), "missing status acknowledgment is unconfirmed");
        com.pushio.manager.PIOMCMessageStatusListener timedOut = sdk.statusListener;
        PushIOManagerFlutterPlugin.MessageCenterReply reserved = PushIOManagerFlutterPlugin.messageStatusRequests.get("m");
        check(reserved.result == null && reserved.owner.get() == plugin && plugin.messageCenterReplies.isEmpty(),
                "timed-out reservation drops the Flutter result and weakly references the engine");
        Map<String,Object> opposite = Map.of("messageID", "m", "status", true);
        overlap = call(second, "trackMessageCenterMessageStatus", opposite);
        check("message_status_in_progress".equals(overlap.code) && sdk.statusListener == timedOut && !sdk.lastStatus,
                "opposite status from a second engine cannot replace a timed-out SDK listener");
        timedOut.onSuccess();
        plugin.mUIThreadHandler.drain();
        check(status.count() == 1 && !PushIOManagerFlutterPlugin.messageStatusRequests.containsKey("m"),
                "late acknowledgment releases the reservation without a second reply");
        Reply retried = call(second, "trackMessageCenterMessageStatus", opposite);
        check(retried.count() == 0 && sdk.lastStatus && sdk.statusListener != timedOut,
                "second engine can submit its opposite update after the old acknowledgment");
        timedOut.onSuccess();
        plugin.mUIThreadHandler.drain();
        check(retried.count() == 0, "old success cannot acknowledge a retry");
        sdk.statusListener.onFailure("m", "retry rejected");
        second.mUIThreadHandler.drain();
        check(retried.count() == 1 && "message_status_error".equals(retried.code) && "retry rejected".equals(retried.message),
                "retried update reports only its own native result");
        count = call(plugin, "getMessageCenterUnreadCount", "Primary");
        status = call(plugin, "trackMessageCenterMessageStatus", mutation);
        plugin.onDetachedFromEngine(new FlutterPluginBinding());
        reserved = PushIOManagerFlutterPlugin.messageStatusRequests.get("m");
        check(reserved.result == null && reserved.owner.get() == plugin && plugin.messageCenterReplies.isEmpty(),
                "detached reservation holds no Flutter result and weakly references the engine");
        sdk.statusListener.onSuccess();
        sdk.countCallback.onUnreadCount(1);
        plugin.mUIThreadHandler.drain();
        check(status.count() == 1 && count.count() == 1 && "engine_detached".equals(status.code)
                && "engine_detached".equals(count.code), "engine detach completes both outstanding callbacks once");
        second.onDetachedFromEngine(new FlutterPluginBinding());
    }
    public static void main(String[] args)throws Exception {
        messageControls();
        requiredEventInputs();
        collectorCopies();
        references();
        Map<String,Object> geo=region("geofence");geo.put("deviceBearing",null);geo.put("deviceSpeed",null);geo.put("dwellTime",null);
        PIOGeoRegion g=PIOUtils.geoRegionFromMap(geo,PIORegionEventType.GEOFENCE_ENTRY);
        check(g.numericSets==0,"null geofence fields must preserve native defaults");
        geo.put("deviceBearing",0.0);geo.put("deviceSpeed",1.5);geo.put("dwellTime",0);
        g=PIOUtils.geoRegionFromMap(geo,PIORegionEventType.GEOFENCE_EXIT);
        check(g.numericSets==3&&g.bearing==0&&g.speed==1.5&&g.dwellTime==0,"geofence zero and populated numbers survive");
        Map<String,Object> beacon=region("beacon");beacon.put("iBeaconMajor",null);beacon.put("iBeaconMinor",null);beacon.put("dwellTime",null);
        check(PIOUtils.beaconRegionFromMap(beacon,PIORegionEventType.BEACON_ENTRY).numericSets==0,"Eddystone beacon needs no iBeacon numbers");
        beacon.put("iBeaconMajor",0);beacon.put("iBeaconMinor",7);beacon.put("dwellTime",0);
        PIOBeaconRegion b=PIOUtils.beaconRegionFromMap(beacon,PIORegionEventType.BEACON_EXIT);
        check(b.numericSets==3&&b.major==0&&b.minor==7,"beacon zero and populated numbers survive");
        PushIOManagerFlutterPlugin p=attached();PushIOManager sdk=PushIOManager.instance;
        sdk.registeredUserId="account-A";
        sdk.references=List.of("reference-A");sdk.activeReference="reference-A";
        sdk.inbox.put("account-A",List.of(new PIOMCMessage("private-A")));
        sdk.inbox.put("account-B",List.of(new PIOMCMessage("private-B")));
        Reply beforeSwitch=call(p,"fetchMessagesForMessageCenter","Primary");
        check("private-A".equals(((Map<?,?>)((List<?>)beforeSwitch.value).get(0)).get("messageID")),"fixture starts with A's private inbox");
        Reply userReply=new Reply(),afterSwitch=new Reply();
        userReply.onSuccess=()->p.onMethodCall(new MethodCall("fetchMessagesForMessageCenter","Primary"),afterSwitch);
        p.onMethodCall(new MethodCall("registerUserId","account-B"),userReply);
        check(userReply.count()==0&&afterSwitch.count()==0&&"account-B".equals(sdk.submittedUserId),"awaiting registration must not refresh A's inbox while B is pending");
        check("account-A".equals(call(p,"getRegisteredUserId",null).value),"the native identity remains A during lookup");
        check(sdk.referenceRemovals==0&&sdk.references.equals(List.of("reference-A"))&&"reference-A".equals(sdk.activeReference),"Flutter must not clear A's references while B's registration is pending");
        sdk.registeredUserId="account-B";p.mUIThreadHandler.advanceTime(100);
        check(sdk.referenceRemovals==0&&sdk.references.equals(List.of("reference-A")),"Flutter leaves stored references under native ownership after switching");
        check(userReply.successes==1&&afterSwitch.successes==1&&((List<?>)afterSwitch.value).size()==1&&"private-B".equals(((Map<?,?>)((List<?>)afterSwitch.value).get(0)).get("messageID")),"inbox refresh after successful registration returns only B's message");
        p.mUIThreadHandler.advanceTime(100);
        check(userReply.count()==1&&afterSwitch.count()==1&&p.mUIThreadHandler.delayed.isEmpty(),"successful user registration completes once and removes polling");
        Reply supersededUser=call(p,"registerUserId","older-user");
        Reply latestUser=call(p,"registerUserId","newer-user");
        check(supersededUser.errors==1&&"user_registration_superseded".equals(supersededUser.code)&&"newer-user".equals(sdk.submittedUserId),"a newer request supersedes the pending Future and reaches the native SDK");
        sdk.registeredUserId="newer-user";p.mUIThreadHandler.advanceTime(100);
        check(latestUser.successes==1&&supersededUser.count()==1,"only the latest pending registration completes successfully");
        userReply=call(p,"registerUserId","");
        check(userReply.errors==1&&"newer-user".equals(sdk.submittedUserId),"empty user ID remains rejected without a native mutation");
        sdk.registeredUserId="account-B";
        userReply=call(p,"registerUserId","ACCOUNT-B");
        check(userReply.count()==0,"case-distinct identities must not complete against the previous user");
        sdk.registeredUserId="ACCOUNT-B";p.mUIThreadHandler.advanceTime(100);
        check(userReply.successes==1,"case-distinct registration completes only for the exact identity");
        userReply=call(p,"registerUserId","never-active");p.mUIThreadHandler.advanceTime(30_000);
        check(userReply.errors==1&&"Unable to save UserId".equals(userReply.code)&&p.mUIThreadHandler.delayed.isEmpty(),"a failed native switch times out without reporting success or retaining polling");
        sdk.synchronousUserRegistration=true;userReply=call(p,"registerUserId","synchronous-user");
        check(userReply.successes==1&&p.mUIThreadHandler.delayed.isEmpty(),"synchronous SDK identity updates still complete immediately");
        sdk.synchronousUserRegistration=false;
        PushIOManagerFlutterPlugin identityEngine=new PushIOManagerFlutterPlugin();identityEngine.onAttachedToEngine(new FlutterPluginBinding());
        userReply=call(identityEngine,"registerUserId","detached-user");identityEngine.onDetachedFromEngine(new FlutterPluginBinding());
        check(userReply.errors==1&&"engine_detached".equals(userReply.code)&&identityEngine.mUIThreadHandler.delayed.isEmpty(),"engine detach fails the pending identity Future and removes polling");
        latestUser=call(p,"registerUserId","other-user");
        check(latestUser.count()==0&&"other-user".equals(sdk.submittedUserId),"another engine may submit a newer native identity request after detach");
        sdk.registeredUserId="other-user";p.mUIThreadHandler.advanceTime(100);identityEngine.mUIThreadHandler.advanceTime(100);
        check(latestUser.successes==1&&userReply.count()==1,"the new engine completes without replying again to the detached engine");
        Reply r=call(p,"isResponsysPush",Map.of("from","another-provider"));
        check(r.count()==1&&r.successes==1&&Boolean.FALSE.equals(r.value),"foreign push returns false without throwing");
        r=call(p,"isResponsysPush",null);
        check(r.count()==1&&Boolean.FALSE.equals(r.value),"missing push payload returns false");
        for(Object marker:Arrays.asList(null,"","other",123,true)){
            Map<String,Object> payload=new HashMap<>();payload.put("rsys_src",marker);
            r=call(p,"isResponsysPush",payload);
            check(r.count()==1&&r.successes==1&&Boolean.FALSE.equals(r.value),"non-Responsys marker returns false: "+marker);
        }
        for(String marker:List.of("orcl","ORCL")){
            r=call(p,"isResponsysPush",Map.of("rsys_src",marker));
            check(r.count()==1&&r.successes==1&&Boolean.TRUE.equals(r.value),"Responsys marker matches without case sensitivity");
        }
        Map<String,Object> category=new HashMap<>();category.put("orcl_category","cart");
        category.put("orcl_btns",List.of(Map.of("id","buy","action","OPEN_APP","label","Buy")));
        r=call(p,"addInteractiveNotificationCategory",category);
        check(r.count()==1&&r.successes==1&&sdk.categories==1&&"cart".equals(sdk.category.category)
                &&"buy".equals(sdk.category.buttons.get(0).id)&&"OPEN_APP".equals(sdk.category.buttons.get(0).action)
                &&"Buy".equals(sdk.category.buttons.get(0).label),"accepted notification category preserves its button fields");
        sdk.categorySaved=false;r=call(p,"addInteractiveNotificationCategory",category);
        check(r.count()==1&&r.errors==1&&"invalid_notification_category".equals(r.code),"native category save rejection returns a named error");
        sdk.categorySaved=true;category.put("orcl_btns",List.of());
        r=call(p,"addInteractiveNotificationCategory",category);
        check(r.count()==1&&r.errors==1&&"invalid_notification_category".equals(r.code),"SDK rejection of an empty button list is not success");
        category.put("orcl_category","");int beforeCategories=sdk.categories;
        r=call(p,"addInteractiveNotificationCategory",category);
        check(r.count()==1&&r.errors==1&&sdk.categories==beforeCategories,"invalid category conversion fails before the SDK call");
        r=call(p,"addInteractiveNotificationCategory",null);
        check(r.count()==1&&r.errors==1&&"invalid_notification_category".equals(r.code)&&sdk.categories==beforeCategories,"null category fails once without calling the SDK");
        Map<String,Object> conversion=new HashMap<>();conversion.put("conversionType",5);conversion.put("orderId","order");conversion.put("orderTotal",null);
        r=call(p,"trackConversionEvent",conversion);check(r.errors==1&&"invalid_conversion".equals(r.code)&&sdk.conversions==0,"missing order total completes with error");
        conversion.put("orderTotal",0.0);conversion.put("orderId",null);
        r=call(p,"trackConversionEvent",conversion);check(r.errors==1&&sdk.conversions==0,"missing order ID completes with error");
        conversion.put("orderId","order");conversion.put("orderQuantity",null);
        r=call(p,"trackConversionEvent",conversion);check(r.successes==1&&sdk.conversion.amount==0&&sdk.conversion.quantity==0,"zero total reaches native validation; nullable quantity keeps default");
        conversion.put("orderTotal",12.5);conversion.put("orderQuantity",2);
        r=call(p,"trackConversionEvent",conversion);check(r.successes==1&&sdk.conversion.amount==12.5&&sdk.conversion.quantity==2,"conversion numbers survive");
        Map<String,Object> button=new HashMap<>();button.put("title","Close");button.put("width",null);button.put("height",null);
        r=call(p,"setInAppCustomCloseButton",button);check(r.successes==1&&sdk.buttons==1,"custom button map reaches SDK exactly once");
        check(Button.last.dimensions.width==30&&Button.last.dimensions.height==30,"nullable button dimensions use visible defaults");
        button.put("width",40.0);button.put("height",20.0);call(p,"setInAppCustomCloseButton",button);
        check(Button.last.dimensions.width==40&&Button.last.dimensions.height==20,"explicit button dimensions survive");
        p.mActivity=null;r=call(p,"setInAppCustomCloseButton",button);check(r.errors==1&&r.code!=null,"missing activity completes with named error");p.mActivity=new Activity();
        Reply first=call(p,"registerApp",false);PushIOListener old=sdk.listener;
        Reply overlap=call(p,"registerAppForPush",Map.of("enablePushNotifications",true,"useLocation",false));
        check(overlap.errors==1&&"registration_in_progress".equals(overlap.code)&&sdk.registrations==1,"overlap rejected without replacing listener");
        old.onPushIOSuccess();old.onPushIOSuccess();p.mUIThreadHandler.drain();check(first.successes==1&&first.count()==1,"registration callback completes once");
        Reply retry=call(p,"registerAppForPush",Map.of("enablePushNotifications",false,"useLocation",true));
        old.onPushIOError("stale");p.mUIThreadHandler.drain();check(retry.count()==0,"old callback cannot complete next registration");
        sdk.listener.onPushIOError("network");p.mUIThreadHandler.drain();check(retry.errors==1&&retry.count()==1,"registration errors complete and clear state");
        sdk.throwRegistration=true;r=call(p,"registerApp",false);p.mUIThreadHandler.drain();check(r.errors==1&&r.count()==1,"synchronous throw completes with error");
        sdk.throwRegistration=false;r=call(p,"registerApp",false);sdk.listener.onPushIOSuccess();p.mUIThreadHandler.drain();check(r.successes==1,"retry succeeds after synchronous throw");
        check(sdk.updates.size()==1,"Message Center listener registered on attach");
        MethodChannel attachedChannel=p.channel;sdk.updates.get(0).onUpdate(List.of("inbox","offers"));p.mUIThreadHandler.drain();
        check(attachedChannel.methods.contains("onMessageCenterUpdate")&&attachedChannel.payloads.contains("inbox, offers"),"Message Center update reaches Flutter");
        call(p,"setExecuteRsysWebUrl",true);sdk.iam.onSuccess(null,"app://offer",null);p.mUIThreadHandler.drain();
        check(attachedChannel.payloads.get(attachedChannel.payloads.size()-1).equals(Map.of("deeplinkUrl","app://offer")),"IAM success omits null URL values");
        sdk.iam.onFailure(null,null);p.mUIThreadHandler.drain();check(attachedChannel.payloads.get(attachedChannel.payloads.size()-1).equals(Map.of()),"IAM failure omits null values");
        java.lang.reflect.Method email=p.getClass().getDeclaredMethod("trackEmailConversion",Intent.class);email.setAccessible(true);email.invoke(p,new Intent());
        sdk.email.onDeepLinkReceived(null,"https://example.test/offer");p.mUIThreadHandler.drain();
        check(attachedChannel.payloads.get(attachedChannel.payloads.size()-1).equals(Map.of("weblinkUrl","https://example.test/offer")),"app-open callback omits null values");
        p.onDetachedFromEngine(new FlutterPluginBinding());int delivered=attachedChannel.methods.size();sdk.updates.get(0).onUpdate(List.of("late"));p.mUIThreadHandler.drain();
        check(sdk.removals==0&&sdk.updates.size()==1&&attachedChannel.methods.size()==delivered,"detach removes its weak target and keeps the shared SDK listener");
        p.onAttachedToEngine(new FlutterPluginBinding());check(sdk.updates.size()==1,"reattaching same plugin does not duplicate retained native listener");

        r=call(p,"setBooleanPreference",Map.of("key","undeclared","value",true));
        check(r.errors==1&&r.successes==0,"Boolean preference failure is not reported as success");
        sdk.preferenceSaved=true;r=call(p,"setBooleanPreference",Map.of("key","declared","value",true));
        check(r.successes==1&&r.count()==1,"Boolean preference success completes once");

        for(String name:List.of("onGeoRegionEntered","onGeoRegionExited","onBeaconRegionEntered","onBeaconRegionExited")){
            OptionalLocation.available=false;int before=sdk.regions;
            r=call(p,name,region(name.contains("Geo")?"geofence":"beacon"));
            check(r.errors==1&&"location_sdk_unavailable".equals(r.code)&&sdk.regions==before,"missing optional SDK fails before "+name);
            OptionalLocation.available=true;r=call(p,name,new HashMap<String,Object>());
            check(r.errors==1&&"region_error".equals(r.code)&&sdk.regions==before+1,"native null region ID gets a valid error code for "+name);
        }

        java.lang.reflect.Method format=PIOUtils.class.getDeclaredMethod("getDateAsString",Date.class);format.setAccessible(true);
        Locale originalLocale=Locale.getDefault();TimeZone originalZone=TimeZone.getDefault();
        try{
            TimeZone.setDefault(TimeZone.getTimeZone("UTC"));
            for(Locale locale:List.of(Locale.forLanguageTag("ar-EG"),Locale.forLanguageTag("th-TH"))){
                Locale.setDefault(locale);
                check("1970-01-01T00:00:00+0000".equals(format.invoke(null,new Date(0))),"timestamp uses Gregorian year and ASCII digits under "+locale);
            }
        }finally{Locale.setDefault(originalLocale);TimeZone.setDefault(originalZone);}

        java.lang.reflect.Method notify=p.getClass().getDeclaredMethod("notifyApp");notify.setAccessible(true);
        Intent push=new Intent("test.app.intent.action.PROCESS_RSYS_DEEPLINK","app://offer");
        call(p,"setInterceptDeepLink",false);int received=p.channel.methods.size();
        check(!p.onNewIntent(push),"disabled deep-link interception declines the intent");
        notify.invoke(p);p.mUIThreadHandler.advanceTime(1500);check(p.channel.methods.size()==received,"disabled deep-link interception emits no callback");
        call(p,"setInterceptDeepLink",true);check(p.onNewIntent(push),"enabled deep-link interception accepts the intent");
        notify.invoke(p);p.mUIThreadHandler.advanceTime(1500);check(p.channel.methods.size()==received+1,"enabled deep-link interception emits one callback");
        p.onNewIntent(push);notify.invoke(p);call(p,"setInterceptDeepLink",false);p.mUIThreadHandler.advanceTime(1500);
        check(p.channel.methods.size()==received+1,"disabling interception discards a queued notification");

        call(p,"setExecuteRsysWebUrl",true);call(p,"setExecuteRsysWebUrl",true);
        check(sdk.iamListeners.size()==1,"repeated IAM enable uses one SDK listener");
        received=p.channel.methods.size();for(PIORsysIAMHyperlinkListener listener:sdk.iamListeners)listener.onSuccess(null,"app://one",null);p.mUIThreadHandler.drain();
        check(p.channel.methods.size()==received+1,"one SDK IAM event emits one Flutter callback");
        sdk.iam.onFailure(null,"queued");call(p,"setExecuteRsysWebUrl",false);p.mUIThreadHandler.drain();
        check(p.channel.methods.size()==received+1,"disabling IAM interception suppresses a queued callback");
        call(p,"setExecuteRsysWebUrl",true);sdk.iam.onFailure(null,"old subscription");
        call(p,"setExecuteRsysWebUrl",false);call(p,"setExecuteRsysWebUrl",true);p.mUIThreadHandler.drain();
        check(p.channel.methods.size()==received+1,"reenabling IAM interception does not revive a previous queued callback");
        PushIOManagerFlutterPlugin second=new PushIOManagerFlutterPlugin();second.onAttachedToEngine(new FlutterPluginBinding());
        call(second,"setExecuteRsysWebUrl",true);sdk.iam.onFailure("request","failure");second.mUIThreadHandler.drain();
        check(sdk.iamListeners.size()==1&&second.channel.methods.size()==1,"another engine reuses listener and receives callbacks without an Activity");
        second.onDetachedFromEngine(new FlutterPluginBinding());sdk.iam.onFailure(null,"late");second.mUIThreadHandler.drain();
        check(second.channel.methods.size()==1,"detached IAM owner receives no callbacks");

        second.onAttachedToEngine(new FlutterPluginBinding());first=call(p,"registerApp",false);old=sdk.listener;
        overlap=call(second,"registerApp",false);
        check(overlap.errors==1&&"registration_in_progress".equals(overlap.code)&&sdk.listener==old,"two engines cannot overwrite SDK registration listener");
        p.onDetachedFromEngine(new FlutterPluginBinding());check(first.errors==1&&"engine_detached".equals(first.code),"detach cancels pending Dart registration once");
        overlap=call(second,"registerApp",false);check(overlap.errors==1&&sdk.listener==old,"native slot remains reserved until detached owner's response");
        old.onPushIOSuccess();p.mUIThreadHandler.drain();check(first.count()==1,"native completion does not reply twice after detach");
        retry=call(second,"registerApp",false);PushIOListener next=sdk.listener;
        old.onPushIOError("stale");p.mUIThreadHandler.drain();check(retry.count()==0&&sdk.listener==next,"detached owner's stale callback cannot steal new registration");
        next.onPushIOSuccess();second.mUIThreadHandler.drain();check(retry.successes==1,"another engine registers after old native operation completes");

        int fetched=sdk.richFetches;
        for(String id:Arrays.asList(null,"")){
            r=call(second,"fetchRichContentForMessage",id);
            check(r.count()==1&&r.errors==1&&"invalid_message_id".equals(r.code)&&sdk.richFetches==fetched,"empty rich-content ID fails before SDK call");
        }
        Reply richFirst=call(second,"fetchRichContentForMessage","m1");
        PIOMCRichContentListener richOld=sdk.richListeners.get("m1");
        Reply richOverlap=call(second,"fetchRichContentForMessage","m1");
        check(richOverlap.count()==1&&richOverlap.errors==1&&"rich_content_in_progress".equals(richOverlap.code)&&sdk.richFetches==fetched+1,"same-engine rich overlap cannot replace SDK listener");
        PushIOManagerFlutterPlugin richEngine=new PushIOManagerFlutterPlugin();richEngine.onAttachedToEngine(new FlutterPluginBinding());
        richOverlap=call(richEngine,"fetchRichContentForMessage","m1");
        check(richOverlap.count()==1&&richOverlap.errors==1&&sdk.richListeners.get("m1")==richOld,"another engine cannot overwrite the same message listener");
        Reply richDifferent=call(richEngine,"fetchRichContentForMessage","m2");
        check(richDifferent.count()==0&&sdk.richFetches==fetched+2,"different message IDs may fetch concurrently");
        richOld.onSuccess("m1","first body");richOld.onSuccess("m1","duplicate");second.mUIThreadHandler.drain();
        check(richFirst.count()==1&&richFirst.successes==1&&richFirst.value.equals(Map.of("messageID","m1","richContent","first body")),"rich success completes exactly once with matching content");
        sdk.richListeners.get("m2").onFailure("m2",new PIOMCMessageError());richEngine.mUIThreadHandler.drain();
        check(richDifferent.count()==1&&richDifferent.errors==1&&"m2".equals(richDifferent.code),"rich failure reaches its owner once");
        Reply richRetry=call(second,"fetchRichContentForMessage","m1");
        PIOMCRichContentListener richNext=sdk.richListeners.get("m1");
        richOld.onFailure("m1",new PIOMCMessageError());second.mUIThreadHandler.drain();
        check(richRetry.count()==0,"stale rich callback cannot finish a later request");
        richNext.onSuccess("m1","new body");second.mUIThreadHandler.drain();
        check(richRetry.count()==1&&richRetry.successes==1,"same-ID retry works after completion");
        for(boolean runtime:List.of(false,true)){
            sdk.throwRich=!runtime;sdk.throwRichRuntime=runtime;
            r=call(richEngine,"fetchRichContentForMessage","throws");richEngine.mUIThreadHandler.drain();
            check(r.count()==1&&r.errors==1&&"rich_content_error".equals(r.code),"synchronous rich failure completes once");
            sdk.throwRich=false;sdk.throwRichRuntime=false;
            Reply afterThrow=call(richEngine,"fetchRichContentForMessage","throws");
            sdk.richListeners.get("throws").onSuccess("throws","recovered");richEngine.mUIThreadHandler.drain();
            check(afterThrow.count()==1&&afterThrow.successes==1,"rich slot released after synchronous failure");
        }
        Reply cancelledRich=call(richEngine,"fetchRichContentForMessage","detached");
        PIOMCRichContentListener detachedRich=sdk.richListeners.get("detached");
        richEngine.onDetachedFromEngine(new FlutterPluginBinding());
        check(cancelledRich.count()==1&&cancelledRich.errors==1&&"engine_detached".equals(cancelledRich.code),"detach cancels pending rich Future");
        r=call(second,"fetchRichContentForMessage","detached");
        check(r.errors==1&&"rich_content_in_progress".equals(r.code),"native rich slot stays reserved until old response");
        detachedRich.onSuccess("detached","late");richEngine.mUIThreadHandler.drain();
        check(cancelledRich.count()==1,"late rich callback does not reply again after detach");
        richRetry=call(second,"fetchRichContentForMessage","detached");
        richNext=sdk.richListeners.get("detached");detachedRich.onSuccess("detached","stale");richEngine.mUIThreadHandler.drain();
        check(richRetry.count()==0,"detached owner's stale callback cannot steal new rich result");
        richNext.onSuccess("detached","current");second.mUIThreadHandler.drain();
        check(richRetry.count()==1&&richRetry.successes==1,"another engine fetches after detached operation finishes");
        richEngine.onAttachedToEngine(new FlutterPluginBinding());
        Reply queuedRich=call(richEngine,"fetchRichContentForMessage","queued");
        sdk.richListeners.get("queued").onSuccess("queued","old channel");
        richEngine.onDetachedFromEngine(new FlutterPluginBinding());richEngine.onAttachedToEngine(new FlutterPluginBinding());
        check(queuedRich.count()==1&&queuedRich.errors==1,"detach cancels even when native completion is queued");
        richEngine.mUIThreadHandler.drain();
        check(queuedRich.count()==1,"queued native completion cannot enter a reattached engine");
        richRetry=call(second,"fetchRichContentForMessage","queued");
        sdk.richListeners.get("queued").onSuccess("queued","new channel");second.mUIThreadHandler.drain();
        check(richRetry.count()==1&&richRetry.successes==1,"queued terminal response releases same-ID reservation");
        richEngine.onDetachedFromEngine(new FlutterPluginBinding());

        int bannerCalls=sdk.bannerCalls;
        for(double height:new double[]{50,201,Double.NaN,Double.POSITIVE_INFINITY}){
            r=call(second,"setInAppMessageBannerHeight",height);
            check(r.count()==1&&r.errors==1&&"invalid_banner_height".equals(r.code)&&sdk.bannerCalls==bannerCalls,"invalid banner height is rejected without native mutation");
        }
        sdk.bannerSaved=false;r=call(second,"setInAppMessageBannerHeight",150.0);
        check(r.count()==1&&r.errors==1&&"invalid_banner_height".equals(r.code),"SDK banner rejection propagates");
        sdk.bannerSaved=true;
        for(double height:new double[]{100,200}){
            r=call(second,"setInAppMessageBannerHeight",height);
            check(r.count()==1&&r.successes==1&&sdk.bannerHeight==(int)height,"allowed banner boundary is saved");
        }

        PushIOManagerFlutterPlugin queued=new PushIOManagerFlutterPlugin();queued.onAttachedToEngine(new FlutterPluginBinding());
        MethodChannel oldChannel=queued.channel;
        sdk.updates.get(0).onUpdate(List.of("old"));
        queued.onDetachedFromEngine(new FlutterPluginBinding());queued.onAttachedToEngine(new FlutterPluginBinding());
        MethodChannel newChannel=queued.channel;queued.mUIThreadHandler.drain();second.mUIThreadHandler.drain();
        check(oldChannel.methods.isEmpty()&&newChannel.methods.isEmpty(),"queued MC event cannot enter a replacement channel");
        int secondEvents=second.channel.methods.size();sdk.updates.get(0).onUpdate(List.of("current"));
        queued.mUIThreadHandler.drain();second.mUIThreadHandler.drain();
        check(newChannel.methods.size()==1&&second.channel.methods.size()==secondEvents+1,"one MC event fans out once to each attached engine");
        queued.onDetachedFromEngine(new FlutterPluginBinding());
        List<WeakReference<?>> detachedRefs=new ArrayList<>();
        for(int i=0;i<4;i++)detachedRefs.addAll(detachedEngine());
        check(sdk.updates.size()==1,"engine churn retains one SDK MC listener even when native remove is broken");
        for(int i=0;i<20&&detachedRefs.stream().anyMatch(ref->ref.get()!=null);i++){System.gc();Thread.sleep(10);}
        check(detachedRefs.stream().allMatch(ref->ref.get()==null),"detached MC engines and channels are collectible");
        System.out.println("Android bridge: "+checks+" checks passed");
    }
}
'''


def check_release_shrinking(plugin, out):
    r8 = os.environ.get("R8_JAR")
    if not r8:
        print("Android R8: skipped (set R8_JAR and JAVA_HOME to run)")
        return
    java_home = Path(os.environ["JAVA_HOME"])
    directory = out / "r8"
    classes = directory / "classes"
    classes.mkdir(parents=True)
    plugin_name = "com.pushio.manager.flutter.PushIOManagerFlutterPlugin"
    method_call = "io.flutter.plugin.common.MethodCall"
    result = "io.flutter.plugin.common.MethodChannel$Result"
    sources = {
        "com/pushio/manager/flutter/PushIOManagerFlutterPlugin.java":
            "package com.pushio.manager.flutter;import java.lang.reflect.Method;"
            "import io.flutter.plugin.common.MethodCall;import io.flutter.plugin.common.MethodChannel.Result;"
            "import com.pushio.manager.PushIOManager;import com.pushio.manager.PIOLogger;"
            "public class PushIOManagerFlutterPlugin {"
            + method(plugin, "onMethodCall").replace("@NonNull ", "")
            + method(plugin, "getLibVersion") + "}",
        "io/flutter/plugin/common/MethodCall.java":
            "package io.flutter.plugin.common;public class MethodCall {"
            "public String method;public MethodCall(String name){method=name;}}",
        "io/flutter/plugin/common/MethodChannel.java":
            "package io.flutter.plugin.common;public class MethodChannel {"
            "public interface Result {void success(Object value);void notImplemented();}}",
        "com/pushio/manager/PushIOManager.java":
            "package com.pushio.manager;public class PushIOManager {"
            'public static String getLibVersion(){return "7.0.0";}public String getCurrentActiveReference(){return "ACTIVE";}'
            "public boolean isIAMVideoAutoPlayEnabled(){return true;}"
            "public interface UnreadMessageCountCallback{void onUnreadCount(int count);}"
            "public void getMessageCenterUnreadCount(String name,UnreadMessageCountCallback callback){callback.onUnreadCount(4);}}",
        "com/pushio/manager/PIOLogger.java":
            "package com.pushio.manager;public class PIOLogger {public static void v(String message){}}",
        "com/oracle/cx/mobile/location/OracleCXLocationManager.java":
            "package com.oracle.cx.mobile.location;public class OracleCXLocationManager {"
            'public String getLocationPermissionDeclaredInManifest(){return "LOCATION_PRESENT";}}',
        "AuditR8.java":
            "import " + plugin_name + ";import " + method_call + ";"
            "import io.flutter.plugin.common.MethodChannel.Result;"
            "public class AuditR8 {public static void main(String[] args)throws Exception{"
            "if(args.length==4){Object sdk=new com.pushio.manager.PushIOManager();Class<?> type=Class.forName(args[1]);"
            "Object cb=java.lang.reflect.Proxy.newProxyInstance(type.getClassLoader(),new Class[]{type},"
            "(p,m,a)->{System.out.println(m.getName()+a[0]);return null;});"
            "sdk.getClass().getMethod(args[2],String.class,type).invoke(sdk,args[3],cb);return;}"
            "if(args.length==2){Object sdk=new com.pushio.manager.PushIOManager();"
            "System.out.println(sdk.getClass().getMethod(args[1]).invoke(sdk));return;}"
            "if(args.length==3){Object module=Class.forName(args[1]).getConstructor().newInstance();"
            "System.out.println(module.getClass().getDeclaredMethod(args[2]).invoke(module));return;}"
            "new PushIOManagerFlutterPlugin().onMethodCall(new MethodCall(args[0]),new Result(){"
            'public void success(Object value){System.out.println("SUCCESS "+value);}'
            'public void notImplemented(){System.out.println("MISSING");}});}}',
    }
    for name, content in sources.items():
        path = directory / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content)
    subprocess.run([str(java_home / "bin/javac"), "--release", "17", "-d", str(classes),
                    *[str(directory / name) for name in sources]], check=True)
    input_jar = directory / "input.jar"
    with zipfile.ZipFile(input_jar, "w") as archive:
        for path in classes.rglob("*.class"):
            archive.write(path, path.relative_to(classes))
    host_rules = directory / "host.pro"
    host_rules.write_text("-keep class AuditR8 { public static void main(java.lang.String[]); }\n"
                          "-keep class " + plugin_name + " { public void onMethodCall("
                          + method_call + "," + result + "); }\n")
    for with_rules in (False, True):
        output = directory / ("kept.jar" if with_rules else "shrunk.jar")
        command = [str(java_home / "bin/java"), "-cp", r8, "com.android.tools.r8.R8",
                   "--classfile", "--release", "--lib", str(java_home),
                   "--pg-conf", str(host_rules), "--output", str(output)]
        if with_rules:
            command += ["--pg-conf", str(ROOT / "android/consumer-rules.pro")]
        subprocess.run(command + [str(input_jar)], check=True)
        response = subprocess.check_output([str(java_home / "bin/java"), "-cp", str(output),
                                            "AuditR8", "getLibVersion"], text=True).strip()
        assert response == ("SUCCESS 7.0.0" if with_rules else "MISSING"), response
        if with_rules:
            response = subprocess.check_output([str(java_home / "bin/java"), "-cp", str(output),
                                                "AuditR8", "location",
                                                "com.oracle.cx.mobile.location.OracleCXLocationManager",
                                                "getLocationPermissionDeclaredInManifest"], text=True).strip()
            assert response == "LOCATION_PRESENT", response
            response = subprocess.check_output([str(java_home / "bin/java"), "-cp", str(output),
                                                "AuditR8", "references", "getCurrentActiveReference"], text=True).strip()
            assert response == "ACTIVE", response
            response = subprocess.check_output([str(java_home / "bin/java"), "-cp", str(output),
                                                "AuditR8", "video", "isIAMVideoAutoPlayEnabled"], text=True).strip()
            assert response == "true", response
            response = subprocess.check_output([str(java_home / "bin/java"), "-cp", str(output), "AuditR8", "unread",
                                                "com.pushio.manager.PushIOManager$UnreadMessageCountCallback",
                                                "getMessageCenterUnreadCount", "Primary"], text=True).strip()
            assert response == "onUnreadCount4", response
    assert "consumerProguardFiles 'consumer-rules.pro'" in (ROOT / "android/build.gradle").read_text()
    print("Android R8: consumer rules preserve reflective API, video getter, unread callback, reference getter and optional Location facade; negative control fails as expected")


def main():
    plugin = (JAVA / "PushIOManagerFlutterPlugin.java").read_text()
    utils = (JAVA / "PIOUtils.java").read_text()
    fields = plugin[plugin.index("    private MethodChannel"):plugin.index("    @Override\n    public void onAttachedToEngine")]
    # Expose fields only in the test adapter. Every tested method body is unchanged.
    fields = fields.replace("private ", "")
    methods = "\n".join(method(plugin, name) for name in (
        "onAttachedToEngine", "onDetachedFromEngine", "onMethodCall", "registerApp",
        "registerAppForPush", "registerUserId", "finishUserIdRegistration", "getRegisteredUserId", "fetchMessagesForMessageCenter", "startRegistration", "finishRegistration", "trackConversionEvent",
        "setInAppCustomCloseButton", "onUpdate", "onMessageCenterUpdate",
        "setExecuteRsysWebUrl", "notifyIAMUrlHandler", "trackEmailConversion", "setBooleanPreference",
        "requireLocationSdk", "onGeoRegionEntered", "onGeoRegionExited", "onBeaconRegionEntered", "onBeaconRegionExited",
        "onNewIntent", "handleIntent", "notifyApp", "setInterceptDeepLink",
        "isResponsysPush", "addInteractiveNotificationCategory", "fetchRichContentForMessage",
        "finishRichContent", "setInAppMessageBannerHeight", "getLibVersion",
        "trackMessageCenterMessageStatus", "getMessageCenterUnreadCount", "messageCenterRequest", "messageSetting",
        "setMCMessageReadStatusEnabled", "isMCMessageReadStatusEnabled",
        "setInAppMessageVideoAutoPlay", "setInAppMessageVideoAutoDismiss",
        "getInAppMessageVideoAutoPlayStatus", "getInAppMessageVideoAutoDismissStatus",
        "referenceOperation", "excludeUserIdFromUBI", "getExcludeUserIdFromUBI", "setReferences",
        "setReference", "removeReference", "removeAllReferences", "setCurrentActiveReference",
        "getCurrentActiveReference", "analyticsStrings", "getDataContainerString",
        "copyCollectorEvent", "coreCollector", "coreCollectorTriggerEvent", "coreCollectorTriggerEventImmediately",
        "getCoreCollector", "getCoreCollectorEvent", "getCoreCollectorEventsCount", "collectorPersist",
        "getAnalyticsCollector", "analyticsCollector", "analyticsTriggerEvent", "analyticsTriggerEventImmediately",
        "analyticsString", "analyticsMap", "analyticsParameters", "analyticsRequiredString", "analyticsInt",
        "analyticsSubTotal", "analyticsProduct", "analyticsProducts", "analyticsProductMeta", "analyticsVideoMeta", "analyticsEventMeta",
        "analyticsTriggerProductEvent", "analyticsTriggerProductEventWithMeta", "analyticsTriggerCartEvent",
        "analyticsTriggerVideoLoadEvent",
        "analyticsTriggerVideoLoadMetaEvent",
        "analyticsTriggerVideoPlayEvent",
        "analyticsTriggerVideoResumeEvent",
        "analyticsTriggerVideoPauseEvent",
        "analyticsTriggerVideoSeekEvent",
        "analyticsTriggerVideoCompletionEvent",
        "analyticsTriggerVideoVolumeChangeEvent",
        "analyticsTriggerVideoQuartileEvent",
        "analyticsTriggerVideoBeaconEvent",
        "analyticsTriggerVideoErrorEvent"))
    methods += plugin[plugin.index("    private interface AnalyticsOperation"):plugin.index("    private static ORADataCollector getAnalyticsCollector")]
    utility_methods = "\n".join(method(utils, name) for name in (
        "geoRegionFromMap", "beaconRegionFromMap", "conversionEventFromMap", "getButtonFromJson", "dpToPx",
        "getDateAsString", "getAppStringResource", "notificationCategoryFromMap", "messageCenterMessagesAsList"))
    # Platform methods needed by the unchanged button parser.
    support = SUPPORT.replace("class Activity { static final int MODE_PRIVATE=0; }", "class Activity extends Context { static final int MODE_PRIVATE=0; }")
    support = support.replace("class Context {", "class Context { Resources getResources(){return new Resources();} String getString(int id){return null;} String getPackageName(){return \"test.app\";}")
    with tempfile.TemporaryDirectory(prefix="pushio-android-bridge-") as directory:
        out = Path(directory)
        sources = {
            "Support.java": support,
            "PushIOManagerFlutterPlugin.java": "import java.util.*; import java.util.concurrent.*; import java.lang.reflect.Method; import java.lang.reflect.InvocationTargetException; import java.lang.reflect.Proxy; import java.lang.ref.WeakReference;\nclass PushIOManagerFlutterPlugin implements PIOMessageCenterUpdateListener {\n" + fields + methods.replace("@Override", "").replace("private static ORAProduct ", "static ORAProduct ").replace("private static ORAProductMeta ", "static ORAProductMeta ") + "\n}",
            "PIOUtils.java": "import java.util.*;import java.text.*;import java.lang.reflect.Method;\nclass PIOUtils {\n" + utility_methods + "\n}",
            "AndroidBridgeTest.java": CHECKS,
            "PIOMCMessageStatusListener.java": (
                "package com.pushio.manager; public interface PIOMCMessageStatusListener {"
                "void onSuccess(); void onFailure(String id, String error);}"),
            "PushIOManager.java": (
                "package com.pushio.manager; public class PushIOManager {"
                "public interface UnreadMessageCountCallback {void onUnreadCount(int count);}}"),
            "OracleCXLocationManager.java": "package com.oracle.cx.mobile.location;public class OracleCXLocationManager {}",
        }
        for name, content in sources.items():
            (out / name).write_text(content)
        for available in (False, True):
            fixture = support if available else re.sub(
                r"    // OPTIONAL_REFERENCE_METHODS_BEGIN.*?    // OPTIONAL_REFERENCE_METHODS_END", "", support, flags=re.S)
            if not available:
                fixture = re.sub(r"    public (?:boolean isRead|String getReadTimestamp)\(\)[^\n]+", "", fixture)
            (out / "Support.java").write_text(fixture)
            subprocess.run(["javac", "-d", str(out), *[str(out / name) for name in sources]], check=True)
            subprocess.run(["java", "-Dreferences.available=" + str(available).lower(),
                            "-cp", str(out), "AndroidBridgeTest"], check=True)
        check_release_shrinking(plugin, out)


if __name__ == "__main__":
    main()
