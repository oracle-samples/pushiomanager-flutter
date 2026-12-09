# Method names arrive from Dart and are looked up through reflection.
-keepclassmembers class com.pushio.manager.flutter.PushIOManagerFlutterPlugin {
    private void *(io.flutter.plugin.common.MethodCall, io.flutter.plugin.common.MethodChannel$Result);
}

# Optional reference APIs are discovered by name on supported SDK versions.
-keepclassmembers class com.pushio.manager.PushIOManager {
    public void excludeUserIdFromUBI(boolean);
    public boolean getExcludeUserIdFromUBI();
    public void setReferences(java.util.List, java.lang.String);
    public void setReference(java.lang.String, java.lang.String);
    public void removeReference(java.lang.String);
    public void removeAllReferences();
    public void setCurrentActiveReference(java.lang.String);
    public java.lang.String getCurrentActiveReference();
}

# Core event counts support both the legacy and callback SDK signatures.
-keepclassmembers class com.oracle.cx.mobilesdk.ORABaseDataCollector {
    public *** getEventsCount(...);
}
-keep interface com.oracle.cx.mobilesdk.contracts.IORABaseDataCollector$EventCountCallback {
    *;
}

# The base SDK discovers this optional facade and invokes its public methods by name.
-keep class com.oracle.cx.mobile.location.OracleCXLocationManager {
    public *;
}

-keepclassmembers class com.pushio.manager.PushIOManager {
    public void trackMessageCenterMessageStatus(java.lang.String, boolean, com.pushio.manager.PIOMCMessageStatusListener);
    public void getMessageCenterUnreadCount(java.lang.String, com.pushio.manager.PushIOManager$UnreadMessageCountCallback);
    public void setMCMessageReadStatusEnabled(boolean);
    public boolean isMCMessageReadStatusEnabled();
    public void setIAMVideoAutoPlay(boolean);
    public boolean isIAMVideoAutoPlayEnabled();
    public void setIAMVideoAutoDismiss(boolean);
    public boolean isIAMVideoAutoDismissEnabled();
}
-keep interface com.pushio.manager.PIOMCMessageStatusListener { *; }
-keep interface com.pushio.manager.PushIOManager$UnreadMessageCountCallback { *; }
-keepclassmembers class com.pushio.manager.PIOMCMessage {
    public boolean isRead();
    public java.lang.String getReadTimestamp();
}
