/**
* Copyright © 2026, Oracle and/or its affiliates. All rights reserved.
*
* Licensed under the Universal Permissive License v 1.0 as shown at https://oss.oracle.com/licenses/upl.
*/

package com.pushio.manager.flutter;

import android.app.Activity;
import android.app.Application;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.DialogInterface;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.SharedPreferences;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.text.TextUtils;
import android.util.Log;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.lifecycle.Lifecycle;
import androidx.lifecycle.OnLifecycleEvent;
import androidx.lifecycle.LifecycleObserver;

import com.google.firebase.messaging.RemoteMessage;
import com.oracle.cx.mobilesdk.ORABaseDataCollector;
import com.oracle.cx.mobilesdk.ORABaseConfigSettings;
import com.oracle.cx.mobilesdk.ORAInfinityConfigSettings;
import com.oracle.cx.mobilesdk.contracts.ORAConfigSettings;
import com.oracle.cx.mobilesdk.utils.ORALogger;
import com.oracle.cx.mobilesdk.ORAEventMap;
import com.oracle.cx.mobilesdk.ORADataCollector;
import com.oracle.cx.mobilesdk.ORAEventMeta;
import com.oracle.cx.mobilesdk.ORAEventMedia;
import com.oracle.cx.mobilesdk.ORAVideoMeta;
import com.oracle.cx.mobilesdk.ORAProduct;
import com.oracle.cx.mobilesdk.ORAProductMeta;

import com.oracle.cx.mobilesdk.contracts.IORAConfigSetting;
import com.oracle.cx.mobilesdk.persistent.ORABaseDataContainer;
import com.oracle.cx.mobilesdk.persistent.ORACoreDataContainer;
import com.oracle.cx.mobilesdk.persistent.ORAInfinityDataContainer;
import com.pushio.manager.PIOBadgeSyncListener;
import com.pushio.manager.PIOBeaconRegion;
import com.pushio.manager.PIOConfigurationListener;
import com.pushio.manager.PIOConversionListener;
import com.pushio.manager.PIODeepLinkListener;
import com.pushio.manager.PIOMessageCenterUpdateListener;
import com.pushio.manager.PIOGeoRegion;
import com.pushio.manager.PIOInteractiveNotificationCategory;
import com.pushio.manager.PIOListener;
import com.pushio.manager.PIOLogger;
import com.pushio.manager.PIOMCMessage;
import com.pushio.manager.PIOMCMessageError;
import com.pushio.manager.PIOMCMessageListener;
import com.pushio.manager.PIOMCRichContentListener;
import com.pushio.manager.PIORegionCompletionListener;
import com.pushio.manager.PIORegionEventType;
import com.pushio.manager.PIORegionException;
import com.pushio.manager.PIORsysIAMHyperlinkListener;
import com.pushio.manager.PushIOManager;
import com.pushio.manager.exception.PIOMCMessageException;
import com.pushio.manager.exception.PIOMCRichContentException;
import com.pushio.manager.exception.ValidationException;
import com.pushio.manager.preferences.PushIOPreference;
import com.pushio.manager.tasks.PushIOEngagementListener;
import com.pushio.manager.tasks.PushIOListener;

import org.json.JSONObject;

import java.lang.ref.WeakReference;
import java.lang.reflect.Method;
import java.lang.reflect.InvocationTargetException;
import java.lang.reflect.Proxy;
import java.util.ArrayList;
import java.util.Collections;
import java.util.ConcurrentModificationException;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.WeakHashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.plugin.common.MethodChannel.MethodCallHandler;
import io.flutter.plugin.common.MethodChannel.Result;
import io.flutter.plugin.common.PluginRegistry;
import io.flutter.plugin.common.PluginRegistry.NewIntentListener;
import io.flutter.embedding.engine.plugins.activity.ActivityAware;
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding;
import io.flutter.embedding.engine.plugins.FlutterPlugin.FlutterPluginBinding;
import io.flutter.embedding.engine.plugins.lifecycle.FlutterLifecycleAdapter;

public class PushIOManagerFlutterPlugin
        implements FlutterPlugin, MethodCallHandler, NewIntentListener, ActivityAware, LifecycleObserver,
        PIOMessageCenterUpdateListener {
    private MethodChannel channel;
    private PushIOManager mPushIOManager;
    private Context mContext;
    private Activity mActivity;
    private Handler mUIThreadHandler = new Handler(Looper.getMainLooper());
    private SharedPreferences mPreferences;
    private Intent launchIntent;
    private Result registrationResult;
    private boolean registrationCancelled;
    private boolean engineAttached;
    private ExecutorService coreCollectorExecutor;
    private final Set<CoreCollectorResult> coreCollectorResults =
            Collections.newSetFromMap(new java.util.IdentityHashMap<CoreCollectorResult, Boolean>());

    private static final class CoreCollectorResult {
        final WeakReference<PushIOManagerFlutterPlugin> owner;
        volatile Result result;

        CoreCollectorResult(PushIOManagerFlutterPlugin owner, Result result) {
            this.owner = new WeakReference<>(owner);
            this.result = result;
        }

        void complete(Object value, Exception error) {
            PushIOManagerFlutterPlugin plugin = owner.get();
            if (plugin == null) return;
            plugin.mUIThreadHandler.post(() -> {
                Result reply = result;
                result = null;
                plugin.coreCollectorResults.remove(this);
                if (reply == null) return;
                if (error == null) {
                    reply.success(value);
                } else {
                    Throwable cause = error instanceof InvocationTargetException
                            && error.getCause() != null ? error.getCause() : error;
                    reply.error(cause.getClass().getSimpleName(), cause.getMessage(), null);
                }
            });
        }
    }
    // SDK registration has one listener slot shared by all Flutter engines.
    private static PushIOManagerFlutterPlugin registrationOwner;
    // SDK 7.2.2 has no local user-switch completion callback.
    private static PushIOManagerFlutterPlugin userIdRegistrationOwner;
    private Result userIdRegistrationResult;
    private Runnable userIdRegistrationCheck;
    private static final Map<String, RichContentRequest> richContentRequests = new HashMap<>();
    private static final Set<PushIOManagerFlutterPlugin> messageCenterTargets =
            Collections.newSetFromMap(new WeakHashMap<PushIOManagerFlutterPlugin, Boolean>());
    // The bundled SDK cannot remove listeners, so retain one listener with weak engine targets.
    private static final PIOMessageCenterUpdateListener messageCenterListener = new PIOMessageCenterUpdateListener() {
        @Override
        public void onUpdate(List<String> messages) {
            List<PushIOManagerFlutterPlugin> recipients;
            synchronized (messageCenterTargets) {
                recipients = new ArrayList<>(messageCenterTargets);
            }
            for (PushIOManagerFlutterPlugin recipient : recipients) {
                recipient.onUpdate(messages);
            }
        }
    };

    private static final Map<String, MessageCenterReply> messageStatusRequests = new HashMap<>();
    private final Set<MessageCenterReply> messageCenterReplies = new java.util.HashSet<>();

    private static final class MessageCenterReply implements java.lang.reflect.InvocationHandler, Runnable {
        final WeakReference<PushIOManagerFlutterPlugin> owner;
        final Handler handler;
        final String messageId;
        Result result;

        MessageCenterReply(PushIOManagerFlutterPlugin plugin, Result result, String messageId) {
            this.owner = new WeakReference<>(plugin);
            this.handler = plugin.mUIThreadHandler;
            this.messageId = messageId;
            this.result = result;
        }

        @Override
        public Object invoke(Object proxy, Method method, Object[] args) {
            switch (method.getName()) {
                case "onSuccess":
                    handler.post(() -> finish(null, null, null, null, true));
                    break;
                case "onFailure":
                    handler.post(() -> finish(null, "message_status_error", (String) args[1], args[0], true));
                    break;
                case "onUnreadCount":
                    int count = (Integer) args[0];
                    handler.post(() -> {
                        if (count < 0) {
                            finish(null, "unread_count_error", "The SDK could not read the unread count", null, true);
                        } else {
                            finish(count, null, null, null, true);
                        }
                    });
                    break;
                case "hashCode":
                    return System.identityHashCode(proxy);
                case "equals":
                    return proxy == args[0];
                case "toString":
                    return "FlutterMessageCenterCallback";
            }
            return null;
        }

        @Override
        public void run() {
            finish(null, "callback_timeout", "The SDK did not confirm the Message Center operation", messageId, false);
        }

        void finish(Object value, String code, String message, Object details, boolean nativeFinished) {
            if (nativeFinished && messageId != null) {
                messageStatusRequests.remove(messageId, this);
            }
            if (result == null) return;
            handler.removeCallbacks(this);
            PushIOManagerFlutterPlugin plugin = owner.get();
            if (plugin != null) plugin.messageCenterReplies.remove(this);
            Result reply = result;
            result = null;
            if (code == null) reply.success(value);
            else reply.error(code, message, details);
        }
    }

    private static final class RichContentRequest implements PIOMCRichContentListener {
        final String messageID;
        final WeakReference<PushIOManagerFlutterPlugin> owner;
        final WeakReference<MethodChannel> channel;
        Result result;

        RichContentRequest(String messageID, PushIOManagerFlutterPlugin owner, Result result) {
            this.messageID = messageID;
            this.owner = new WeakReference<>(owner);
            this.channel = new WeakReference<>(owner.channel);
            this.result = result;
        }

        @Override
        public void onSuccess(String messageID, String richContent) {
            Map<String, String> response = new HashMap<>();
            response.put("messageID", messageID);
            response.put("richContent", richContent);
            finishRichContent(this, response, null, null, null);
        }

        @Override
        public void onFailure(String messageID, PIOMCMessageError error) {
            finishRichContent(this, null, TextUtils.isEmpty(messageID) ? "rich_content_error" : messageID,
                    error == null ? "Unable to fetch rich content" : error.getErrorMessage(),
                    error == null ? null : error.getErrorDescription());
        }
    }
    private static volatile WeakReference<PushIOManagerFlutterPlugin> iamOwner = new WeakReference<>(null);
    // The SDK retains every distinct IAM listener and has no removal API.
    private static final PIORsysIAMHyperlinkListener iamListener = new PIORsysIAMHyperlinkListener() {
        @Override
        public void onSuccess(String requestUrl, String deeplinkUrl, String weblinkUrl) {
            Map<String, String> response = new HashMap<>();
            if (requestUrl != null) response.put("requestUrl", requestUrl);
            if (deeplinkUrl != null) response.put("deeplinkUrl", deeplinkUrl);
            if (weblinkUrl != null) response.put("weblinkUrl", weblinkUrl);
            notifyIAMUrlHandler(response);
        }

        @Override
        public void onFailure(String requestUrl, String reason) {
            Map<String, String> response = new HashMap<>();
            if (requestUrl != null) response.put("requestUrl", requestUrl);
            if (reason != null) response.put("error", reason);
            notifyIAMUrlHandler(response);
        }
    };

    @Override
    public void onAttachedToEngine(@NonNull FlutterPluginBinding flutterPluginBinding) {
        PIOLogger.v("FL oATE");

        mContext = flutterPluginBinding.getApplicationContext();

        mPushIOManager = PushIOManager.getInstance(mContext);

        mPreferences = mContext.getSharedPreferences("pushio-flutter", Activity.MODE_PRIVATE);

        channel = new MethodChannel(flutterPluginBinding.getBinaryMessenger(), "pushiomanager_flutter");
        channel.setMethodCallHandler(this);
        engineAttached = true;
        coreCollectorExecutor = Executors.newSingleThreadExecutor();
        synchronized (messageCenterTargets) {
            messageCenterTargets.add(this);
        }
        mPushIOManager.addMessageCenterUpdateListener(messageCenterListener);
    }

    @Override
    public void onAttachedToActivity(ActivityPluginBinding binding) {
        PIOLogger.v("FL oATA");
        binding.addOnNewIntentListener(this);
        mActivity = binding.getActivity();

        Lifecycle lifecycle = FlutterLifecycleAdapter.getActivityLifecycle(binding);
        lifecycle.addObserver(this);

        handleIntent(mActivity.getIntent());
    }

    @Override
    public void onDetachedFromActivityForConfigChanges() {
        PIOLogger.v("FL oDFAFCC");
        mActivity = null;
    }

    @Override
    public void onReattachedToActivityForConfigChanges(ActivityPluginBinding binding) {
        PIOLogger.v("FL oRTACC");

        binding.addOnNewIntentListener(this);
        mActivity = binding.getActivity();

        Lifecycle lifecycle = FlutterLifecycleAdapter.getActivityLifecycle(binding);
        lifecycle.addObserver(this);
    }

    @Override
    public void onDetachedFromActivity() {
        PIOLogger.v("FL oDFA");
        mActivity = null;
    }

    @Override
    public void onMethodCall(@NonNull MethodCall call, @NonNull Result result) {
        try {

            PushIOManagerFlutterPlugin pushIOFlutterPlugin = this;

            final String methodName = call.method;
            PIOLogger.v("FL oMC Plugin Execute: " + methodName);
            Method method = pushIOFlutterPlugin.getClass().getDeclaredMethod(methodName, MethodCall.class,
                    Result.class);
            method.setAccessible(true);
            method.invoke(pushIOFlutterPlugin, call, result);
            method.setAccessible(false);
        } catch (Exception e) {
            PIOLogger.v("FL oMC Exception: " + e.getMessage());
            result.notImplemented();
        }
    }

    @Override
    public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
        PIOLogger.v("FL oDFE");
        engineAttached = false;
        if (userIdRegistrationOwner == this) {
            finishUserIdRegistration("engine_detached", "Flutter engine detached during user registration");
        }
        for (CoreCollectorResult pending : coreCollectorResults) {
            Result reply = pending.result;
            pending.result = null;
            if (reply != null) {
                reply.error("engine_detached", "Flutter engine detached during collector operation", null);
            }
        }
        for (MessageCenterReply pending : new ArrayList<>(messageCenterReplies)) {
            pending.finish(null, "engine_detached", "Flutter engine detached during Message Center operation", null, false);
        }
        coreCollectorResults.clear();
        // Do not interrupt an in-flight native send or stop the process-wide collector.
        coreCollectorExecutor.shutdown();
        if (iamOwner.get() == this) {
            iamOwner = new WeakReference<>(null);
        }
        if (registrationOwner == this && registrationResult != null && !registrationCancelled) {
            registrationCancelled = true;
            registrationResult.error("engine_detached", "Flutter engine detached during registration", null);
            // Reserve the slot until the native callback arrives; it has no request ID.
        }
        launchIntent = null;
        synchronized (messageCenterTargets) {
            messageCenterTargets.remove(this);
        }
        synchronized (richContentRequests) {
            for (RichContentRequest request : richContentRequests.values()) {
                if (request.owner.get() == this && request.result != null) {
                    Result pendingResult = request.result;
                    request.result = null;
                    pendingResult.error("engine_detached", "Flutter engine detached during rich-content fetch", null);
                }
            }
        }
        channel.setMethodCallHandler(null);
    }

    @Override
    public boolean onNewIntent(Intent intent) {
        PIOLogger.v("FL oNI");

        if (intent == null) {
            return false;
        }

        return handleIntent(intent);
    }

    private boolean handleIntent(Intent intent) {
        final String expectedDeepLinkAction = mContext.getPackageName() + ".intent.action.PROCESS_RSYS_DEEPLINK";
        final String expectedAppLinkHost = PIOUtils.getAppStringResource(mContext, "app_links_url_host");

        PIOLogger.v("FL hI expectedAppLinkHost: " + expectedAppLinkHost);

        final String linkIntentAction = intent.getAction();
        final Uri linkIntentDataUri = intent.getData();

        PIOLogger.v("FL hI linkIntentDataUri: " + linkIntentDataUri);

        PIOLogger.v("FL hI Intent Action: " + linkIntentAction);
        if (expectedDeepLinkAction.equalsIgnoreCase(linkIntentAction)) {
            if (!mPreferences.getBoolean("handlePushDeepLink", false)) {
                return false;
            }
            launchIntent = intent;
            return true;
        } else if (linkIntentDataUri != null &&
                !TextUtils.isEmpty(expectedAppLinkHost) &&
                expectedAppLinkHost.equalsIgnoreCase(linkIntentDataUri.getHost())) {
            PIOLogger.v("FL hI tracking email conversion");
            launchIntent = null;
            trackEmailConversion(intent);
            return true;
        } else {
            return false;
        }
    }

    @OnLifecycleEvent(Lifecycle.Event.ON_RESUME)
    private void notifyApp() {

        mUIThreadHandler.postDelayed(new Runnable() {
            @Override
            public void run() {

                if (!engineAttached || launchIntent == null ||
                        !mPreferences.getBoolean("handlePushDeepLink", false)) {
                    PIOLogger.v("FL hPDL Launch Intent is null");
                    return;
                }

                final String uri = launchIntent.getDataString();

                if (!TextUtils.isEmpty(uri)) {
                    channel.invokeMethod("setNotificationDeepLinkHandler", uri);
                    launchIntent = null;
                }
            }
        }, 1500);
    }

    private void getAPIKey(MethodCall call, Result result) {
        result.success(mPushIOManager.getAPIKey());
    }

    private void getLibVersion(MethodCall call, Result result) {
        result.success(PushIOManager.getLibVersion());
    }

    private void getAccountToken(MethodCall call, Result result) {
        result.success(mPushIOManager.getAccountToken());
    }

    private void getExternalDeviceTrackingID(MethodCall call, Result result) {
        result.success(mPushIOManager.getExternalDeviceTrackingID());
    }

    private void setExternalDeviceTrackingID(MethodCall call, Result result) {
        final String edti = call.arguments();
        mPushIOManager.setExternalDeviceTrackingID(edti);
        result.success(null);
    }

    private void getAdvertisingID(MethodCall call, Result result) {
        result.success(mPushIOManager.getAdvertisingID());
    }

    private void setAdvertisingID(MethodCall call, Result result) {
        final String adid = call.arguments();
        mPushIOManager.setAdvertisingID(adid);
        result.success(null);
    }

    private void getRegisteredUserId(MethodCall call, Result result) {
        result.success(mPushIOManager.getRegisteredUserId());
    }

    private void registerUserId(MethodCall call, Result result) {
        final String newUserId = call.arguments();

        if (TextUtils.isEmpty(newUserId)) {
            result.error("UserId is null empty", null, null);
            return;
        }

        if (userIdRegistrationOwner != null) {
            userIdRegistrationOwner.finishUserIdRegistration("user_registration_superseded",
                    "A newer user registration superseded this request");
        }

        userIdRegistrationOwner = this;
        userIdRegistrationResult = result;
        final long deadline = SystemClock.uptimeMillis() + 30_000;
        userIdRegistrationCheck = new Runnable() {
            @Override
            public void run() {
                try {
                    if (newUserId.equals(mPushIOManager.getRegisteredUserId())) {
                        finishUserIdRegistration(null, null);
                    } else if (SystemClock.uptimeMillis() >= deadline) {
                        finishUserIdRegistration("Unable to save UserId",
                                "Timed out waiting for the requested user to become active; the native switch may still complete");
                    } else {
                        mUIThreadHandler.postDelayed(this, 50);
                    }
                } catch (Exception e) {
                    finishUserIdRegistration(e.getClass().getSimpleName(), e.getMessage());
                }
            }
        };
        try {
            mPushIOManager.registerUserId(newUserId);
            userIdRegistrationCheck.run();
        } catch (Exception e) {
            finishUserIdRegistration(e.getClass().getSimpleName(), e.getMessage());
        }
    }

    private void finishUserIdRegistration(String errorCode, String message) {
        if (userIdRegistrationOwner != this) return;
        Result reply = userIdRegistrationResult;
        userIdRegistrationResult = null;
        mUIThreadHandler.removeCallbacks(userIdRegistrationCheck);
        userIdRegistrationCheck = null;
        userIdRegistrationOwner = null;
        if (reply != null) {
            if (errorCode == null) reply.success(null);
            else reply.error(errorCode, message, null);
        }
    }

    private void unregisterUserId(MethodCall call, Result result) {

        mPushIOManager.unregisterUserId();

        final String userId = mPushIOManager.getRegisteredUserId();

        if (TextUtils.isEmpty(userId)) {
            result.success(null);
        } else {
            result.error("Unable to clear UserId", null, null);
        }
    }

    private void declarePreference(MethodCall call, Result result) {
        final String key = call.argument("key");
        final String label = call.argument("label");
        final String typeStr = call.argument("type");

        final PushIOPreference.Type type = PushIOPreference.Type.valueOf(typeStr);

        try {
            mPushIOManager.declarePreference(key, label, type);
            result.success(null);
        } catch (ValidationException e) {
            result.error(e.getMessage(), null, null);
        }
    }

    private void getPreferences(MethodCall call, Result result) {
        List<PushIOPreference> preferences = mPushIOManager.getPreferences();

        if (preferences != null) {
            result.success(PIOUtils.preferencesAsJsonArrayString(preferences));
        } else {
            result.success(null);
        }
    }

    private void getPreference(MethodCall call, Result result) {
        PushIOPreference preference = mPushIOManager.getPreference(call.arguments.toString());

        if (preference != null) {
            result.success(PIOUtils.preferenceAsJsonString(preference));
        } else {
            result.success(null);
        }
    }

    private void setStringPreference(MethodCall call, Result result) {
        final String key = call.argument("key");
        final String value = call.argument("value");

        try {
            boolean prefResult = mPushIOManager.setPreference(key, value);

            if (prefResult) {
                result.success(null);
            } else {
                result.error("Unable to save preference", null, null);
            }
        } catch (ValidationException e) {
            result.error(e.getMessage(), null, null);
        }
    }

    private void setNumberPreference(MethodCall call, Result result) {
        final String key = call.argument("key");
        final Object value = call.argument("value");

        boolean prefResult = false;

        try {
            if (value instanceof Integer) {
                prefResult = mPushIOManager.setPreference(key, (Integer) value);
            } else if (value instanceof Long) {
                prefResult = mPushIOManager.setPreference(key, (Long) value);
            } else if (value instanceof Double) {
                prefResult = mPushIOManager.setPreference(key, (Double) value);
            } else {
                result.error("Not a Number", null, null);
                return;
            }

            if (prefResult) {
                result.success(null);
            } else {
                result.error("Unable to save preference", null, null);
            }

        } catch (ValidationException e) {
            result.error(e.getMessage(), null, null);
        }
    }

    private void setBooleanPreference(MethodCall call, Result result) {
        final String key = call.argument("key");
        final boolean value = call.argument("value");

        try {
            if (mPushIOManager.setPreference(key, value)) {
                result.success(null);
            } else {
                result.error("Unable to save preference", null, null);
            }
        } catch (ValidationException e) {
            result.error(e.getMessage(), null, null);
        }
    }

    private void removePreference(MethodCall call, Result result) {

        final String key = call.arguments.toString();

        if (TextUtils.isEmpty(key)) {
            result.error("Unable to remove preference: Key is null", null, null);
            return;
        }

        mPushIOManager.removePreference(key);

        PushIOPreference preference = mPushIOManager.getPreference(key);

        if (preference == null) {
            result.success(null);
        } else {
            result.error("Unable to remove preference", null, null);
        }
    }

    private void clearAllPreferences(MethodCall call, Result result) {

        mPushIOManager.clearAllPreferences();

        List<PushIOPreference> preferences = mPushIOManager.getPreferences();

        if (preferences == null || preferences.isEmpty()) {
            result.success(null);
        } else {
            result.error("Unable to clear preferences", null, null);
        }
    }

    private void trackEvent(MethodCall call, Result result) {
        final String eventName = call.argument("eventName");
        final Map<String, Object> properties = call.argument("properties");

        mPushIOManager.trackEvent(eventName, properties);
        result.success(null);
    }

    private void fetchMessagesForMessageCenter(MethodCall call, final Result result) {
        final String messageCenter = call.arguments();

        try {
            mPushIOManager.fetchMessagesForMessageCenter(messageCenter, new PIOMCMessageListener() {
                @Override
                public void onSuccess(String messageCenter, List<PIOMCMessage> list) {
                    result.success(PIOUtils.messageCenterMessagesAsList(list));
                }

                @Override
                public void onFailure(String messageCenter, PIOMCMessageError messageError) {
                    result.error(messageError.getErrorMessage(), null, null);
                }
            });
        } catch (PIOMCMessageException e) {
            result.error(e.getMessage(), null, null);
        }
    }

    private void trackMessageCenterMessageStatus(MethodCall call, Result result) {
        Object messageId = call.arguments instanceof Map && call.hasArgument("messageID") ? call.argument("messageID") : null;
        Object status = call.arguments instanceof Map && call.hasArgument("status") ? call.argument("status") : null;
        if (!(messageId instanceof String) || ((String) messageId).isEmpty()
                || !messageId.equals(((String) messageId).trim()) || !(status instanceof Boolean)) {
            result.error("invalid_argument", "A message ID and a Boolean read status are required", null);
            return;
        }
        messageCenterRequest(call, result, (String) messageId, (Boolean) status);
    }

    private void getMessageCenterUnreadCount(MethodCall call, Result result) {
        if (!(call.arguments instanceof String) || ((String) call.arguments).trim().isEmpty()) {
            result.error("invalid_argument", "A Message Center name is required", null);
            return;
        }
        messageCenterRequest(call, result, (String) call.arguments, null);
    }

    private void messageCenterRequest(MethodCall call, Result result, String key, Boolean status) {
        MessageCenterReply pending = new MessageCenterReply(this, result, status == null ? null : key);
        try {
            Class<?> callbackType;
            Method operation;
            if (status == null) {
                callbackType = Class.forName("com.pushio.manager.PushIOManager$UnreadMessageCountCallback");
                operation = PushIOManager.class.getMethod("getMessageCenterUnreadCount", String.class, callbackType);
            } else {
                if (!(Boolean) PushIOManager.class.getMethod("isMCMessageReadStatusEnabled").invoke(mPushIOManager)) {
                    result.error("feature_disabled", "Enable Message Center read status before tracking message status", null);
                    return;
                }
                if (messageStatusRequests.containsKey(key)) {
                    result.error("message_status_in_progress", "A read status update is pending for this message", key);
                    return;
                }
                callbackType = Class.forName("com.pushio.manager.PIOMCMessageStatusListener");
                operation = PushIOManager.class.getMethod("trackMessageCenterMessageStatus", String.class, boolean.class, callbackType);
            }
            Object callback = Proxy.newProxyInstance(callbackType.getClassLoader(), new Class<?>[]{callbackType}, pending);
            messageCenterReplies.add(pending);
            mUIThreadHandler.postDelayed(pending, status == null ? 30_000L : 60_000L);
            if (status == null) {
                operation.invoke(mPushIOManager, key, callback);
            } else {
                messageStatusRequests.put(key, pending);
                operation.invoke(mPushIOManager, key, status, callback);
            }
        } catch (NoSuchMethodException | ClassNotFoundException e) {
            pending.finish(null, "unsupported_operation", "This Android SDK does not support " + call.method, null, true);
        } catch (Exception e) {
            Throwable cause = e.getCause() == null ? e : e.getCause();
            pending.finish(null, "message_center_error", cause.getMessage(), key, true);
        }
    }

    private void setMCMessageReadStatusEnabled(MethodCall call, Result result) {
        messageSetting(call, result, "setMCMessageReadStatusEnabled");
    }

    private void isMCMessageReadStatusEnabled(MethodCall call, Result result) {
        messageSetting(call, result, "isMCMessageReadStatusEnabled");
    }

    private void setInAppMessageVideoAutoPlay(MethodCall call, Result result) {
        messageSetting(call, result, "setIAMVideoAutoPlay");
    }

    private void setInAppMessageVideoAutoDismiss(MethodCall call, Result result) {
        messageSetting(call, result, "setIAMVideoAutoDismiss");
    }

    private void getInAppMessageVideoAutoPlayStatus(MethodCall call, Result result) {
        messageSetting(call, result, "isIAMVideoAutoPlayEnabled");
    }

    private void getInAppMessageVideoAutoDismissStatus(MethodCall call, Result result) {
        messageSetting(call, result, "isIAMVideoAutoDismissEnabled");
    }

    private void messageSetting(MethodCall call, Result result, String nativeMethod) {
        try {
            if (nativeMethod.startsWith("set")) {
                if (!(call.arguments instanceof Boolean)) {
                    result.error("invalid_argument", "Expected a Boolean setting", null);
                    return;
                }
                PushIOManager.class.getMethod(nativeMethod, boolean.class).invoke(mPushIOManager, call.arguments);
                result.success(null);
            } else {
                result.success(PushIOManager.class.getMethod(nativeMethod).invoke(mPushIOManager));
            }
        } catch (NoSuchMethodException e) {
            result.error("unsupported_operation", "This Android SDK does not support " + call.method, null);
        } catch (Exception e) {
            Throwable cause = e.getCause() == null ? e : e.getCause();
            result.error("message_setting_error", cause.getMessage(), null);
        }
    }

    private void trackEngagement(MethodCall call, final Result result) {
        final int metric = (Integer) call.argument("metric");
        final Map<String, String> properties = call.argument("properties");

        mPushIOManager.trackEngagement(metric, properties, new PushIOEngagementListener() {
            @Override
            public void onEngagementSuccess() {
                result.success(null);
            }

            @Override
            public void onEngagementError(String error) {
                result.error(error, null, null);
            }
        });
    }

    private static ORABaseDataCollector getCoreCollector(Context context) {
        synchronized (ORABaseDataCollector.class) {
            try {
                return ORABaseDataCollector.getInstance();
            } catch (IllegalStateException e) {
                if (!(context instanceof Application)) throw e;
                ORABaseDataCollector.setApplication((Application) context);
                return ORABaseDataCollector.getInstance();
            }
        }
    }

    private static ORAEventMap getCoreCollectorEvent(MethodCall call) {
        Object event = call.argument("event");
        if (!(event instanceof Map)) {
            throw new IllegalArgumentException("event must be a map of strings");
        }
        ORAEventMap eventMap = new ORAEventMap();
        for (Map.Entry<?, ?> entry : ((Map<?, ?>) event).entrySet()) {
            if (!(entry.getKey() instanceof String) || !(entry.getValue() instanceof String)) {
                throw new IllegalArgumentException("Event keys and values must be strings");
            }
            eventMap.put((String) entry.getKey(), (String) entry.getValue());
        }
        return eventMap;
    }

    private static void getCoreCollectorEventsCount(ORABaseDataCollector collector,
            CoreCollectorResult pending) throws Exception {
        Class<?> callbackType;
        Method method;
        try {
            callbackType = Class.forName(
                    "com.oracle.cx.mobilesdk.contracts.IORABaseDataCollector$EventCountCallback");
            method = collector.getClass().getMethod("getEventsCount", callbackType);
        } catch (ClassNotFoundException | NoSuchMethodException e) {
            // SDK 7.0.0 exposes only a blocking count; this runs on our worker.
            pending.complete(collector.getClass().getMethod("getEventsCount").invoke(collector), null);
            return;
        }
        Object callback = Proxy.newProxyInstance(callbackType.getClassLoader(),
                new Class<?>[]{callbackType}, (proxy, callbackMethod, args) -> {
                    if ("onResult".equals(callbackMethod.getName())) {
                        pending.complete(args[0], null);
                    } else if ("hashCode".equals(callbackMethod.getName())) {
                        return System.identityHashCode(proxy);
                    } else if ("equals".equals(callbackMethod.getName())) {
                        return proxy == args[0];
                    } else if ("toString".equals(callbackMethod.getName())) {
                        return "FlutterEventCountCallback";
                    }
                    return null;
                });
        method.invoke(collector, callback);
    }

    private void coreCollectorTriggerEvent(MethodCall call, Result result) {
        coreCollector(call, result);
    }

    private void coreCollectorTriggerEventImmediately(MethodCall call, Result result) {
        coreCollector(call, result);
    }

    private void coreCollectorScheduleSend(MethodCall call, Result result) {
        coreCollector(call, result);
    }

    private void coreCollectorScheduleSendAll(MethodCall call, Result result) {
        coreCollector(call, result);
    }

    private void coreCollectorPauseEventTransmission(MethodCall call, Result result) {
        coreCollector(call, result);
    }

    private void coreCollectorResumeEventTransmission(MethodCall call, Result result) {
        coreCollector(call, result);
    }

    private void coreCollectorIsRunning(MethodCall call, Result result) {
        coreCollector(call, result);
    }

    private void coreCollectorGetSettingValue(MethodCall call, Result result) {
        coreCollector(call, result);
    }

    private void coreCollectorSetSetting(MethodCall call, Result result) {
        coreCollector(call, result);
    }

    private static boolean collectorPersist(MethodCall call) {
        Object persist = call.argument("persist");
        if (!(persist instanceof Boolean)) {
            throw new IllegalArgumentException("persist must be a boolean");
        }
        return (Boolean) persist;
    }

    private void coreCollectorGetEventsCount(MethodCall call, Result result) {
        coreCollector(call, result);
    }

    private void coreCollectorSetSDKEnabled(MethodCall call, Result result) {
        coreCollector(call, result);
    }

    private void coreCollectorIsSDKEnabled(MethodCall call, Result result) {
        coreCollector(call, result);
    }

    private void coreCollectorIsAppInForeground(MethodCall call, Result result) {
        coreCollector(call, result);
    }

    private void coreCollectorIsTaskQueueSuspended(MethodCall call, Result result) {
        coreCollector(call, result);
    }

    private void coreCollectorAddEventListener(MethodCall call, Result result) {
        coreCollector(call, result);
    }

    private void coreCollectorRemoveEventListener(MethodCall call, Result result) {
        coreCollector(call, result);
    }

    private void coreCollector(MethodCall call, Result result) {
        try {
            String operation = call.method;
            if ("coreCollectorAddEventListener".equals(operation) || "coreCollectorRemoveEventListener".equals(operation)) {
                result.error("unsupported_operation",
                        "Native event listeners synchronously transform events and cannot be registered "
                                + "from Dart. Flutter cannot remove native-owned listeners.", null);
                return;
            }
            if (!engineAttached) {
                result.error("engine_detached", "Flutter engine is detached", null);
                return;
            }
            CoreCollectorResult pending = new CoreCollectorResult(this, result);
            coreCollectorResults.add(pending);
            final Context context = mContext;
            try {
                coreCollectorExecutor.execute(() -> {
                    if (pending.result == null) return;
                    try {
                        if (operation == null) {
                            throw new IllegalArgumentException("operation must be a string");
                        }
                        ORABaseDataCollector collector = getCoreCollector(context);
                        Object value = null;
                        switch (operation) {
                            case "coreCollectorTriggerEvent":
                                value = copyCollectorEvent(collector.triggerEvent(getCoreCollectorEvent(call)), pending);
                                break;
                            case "coreCollectorTriggerEventImmediately":
                                value = copyCollectorEvent(collector.triggerEventImmediately(getCoreCollectorEvent(call)), pending);
                                break;
                            case "coreCollectorScheduleSend":
                                collector.scheduleSend();
                                break;
                            case "coreCollectorScheduleSendAll":
                                collector.scheduleSendAll();
                                break;
                            case "coreCollectorPauseEventTransmission":
                                collector.pauseEventTransmission();
                                break;
                            case "coreCollectorResumeEventTransmission":
                                collector.resumeEventTransmission();
                                break;
                            case "coreCollectorIsRunning":
                                value = collector.isRunning();
                                break;
                            case "coreCollectorGetSettingValue":
                                value = collector.getSettingValue(getDataContainerString(call, "key"));
                                break;
                            case "coreCollectorSetSetting":
                                value = collector.setSetting(getDataContainerString(call, "key"),
                                        getDataContainerString(call, "value"), collectorPersist(call));
                                break;
                            case "coreCollectorGetEventsCount":
                                getCoreCollectorEventsCount(collector, pending);
                                return;
                            case "coreCollectorSetSDKEnabled":
                                Object enabled = call.argument("enabled");
                                if (!(enabled instanceof Boolean)) {
                                    throw new IllegalArgumentException("enabled must be a boolean");
                                }
                                collector.setSDKEnabled((Boolean) enabled);
                                break;
                            case "coreCollectorIsSDKEnabled":
                                value = collector.isSDKEnabled();
                                break;
                            case "coreCollectorIsAppInForeground":
                                value = collector.isAppInForeground();
                                break;
                            case "coreCollectorIsTaskQueueSuspended":
                                value = collector.isTaskQueueSuspended();
                                break;
                            default:
                                throw new IllegalArgumentException("Unknown core collector operation");
                        }
                        pending.complete(value, null);
                    } catch (Exception e) {
                        if (e instanceof InterruptedException) Thread.currentThread().interrupt();
                        pending.complete(null, e);
                    }
                });
            } catch (Exception e) {
                pending.complete(null, e);
            }
        } catch (Exception e) {
            result.error(e.getClass().getSimpleName(), e.getMessage(), null);
        }
    }

    private static Map<?, ?> copyCollectorEvent(Map<?, ?> event, CoreCollectorResult pending)
            throws InterruptedException {
        while (pending.result != null) {
            try {
                return new HashMap<>(event);
            } catch (ConcurrentModificationException e) {
                // Retry only the copy: the SDK has already accepted the event.
                // This does not make concurrent updates to existing values atomic.
                Thread.sleep(1);
            }
        }
        return null;
    }

    private interface AnalyticsOperation {
        Object run(ORADataCollector collector) throws Exception;
    }

    private static ORADataCollector getAnalyticsCollector(Context context) {
        try {
            return ORADataCollector.getInstance();
        } catch (IllegalStateException e) {
            if (!(context instanceof Application)) throw e;
            ORADataCollector.setApplication((Application) context);
            return ORADataCollector.getInstance();
        }
    }

    private void analyticsCollector(Result result, AnalyticsOperation operation) {
        if (!engineAttached) {
            result.error("engine_detached", "Flutter engine is detached", null);
            return;
        }
        CoreCollectorResult pending = new CoreCollectorResult(this, result);
        coreCollectorResults.add(pending);
        final Context context = mContext;
        try {
            coreCollectorExecutor.execute(() -> {
                if (pending.result == null) return;
                try {
                    Object value = operation.run(getAnalyticsCollector(context));
                    if (value instanceof Map) value = copyCollectorEvent((Map<?, ?>) value, pending);
                    pending.complete(value, null);
                } catch (Exception e) {
                    if (e instanceof InterruptedException) Thread.currentThread().interrupt();
                    pending.complete(null, e);
                }
            });
        } catch (Exception e) {
            pending.complete(null, e);
        }
    }

    private static String analyticsString(Object value) {
        if (value == null || value instanceof String) return (String) value;
        throw new IllegalArgumentException("Expected a string or null");
    }

    private static Map<?, ?> analyticsMap(Object value) {
        if (!(value instanceof Map)) throw new IllegalArgumentException("Expected a map");
        return (Map<?, ?>) value;
    }

    private static Map<String, String> analyticsParameters(Object value) {
        if (value == null) return null;
        Map<String, String> parameters = new HashMap<>();
        for (Map.Entry<?, ?> entry : analyticsMap(value).entrySet()) {
            if (!(entry.getKey() instanceof String) || !(entry.getValue() instanceof String)) {
                throw new IllegalArgumentException("Parameter keys and values must be strings");
            }
            parameters.put((String) entry.getKey(), (String) entry.getValue());
        }
        return parameters;
    }

    private static String[] analyticsStrings(Object value) {
        if (value == null) return null;
        if (!(value instanceof List)) throw new IllegalArgumentException("Expected a string list");
        List<?> list = (List<?>) value;
        String[] strings = new String[list.size()];
        for (int i = 0; i < list.size(); i++) {
            if (!(list.get(i) instanceof String)) {
                throw new IllegalArgumentException("List values must be strings");
            }
            strings[i] = (String) list.get(i);
        }
        return strings;
    }

    private static int analyticsInt(Object value) {
        if (!(value instanceof Integer)) throw new IllegalArgumentException("Expected a 32-bit integer");
        return (Integer) value;
    }

    private static ORAEventMeta analyticsEventMeta(Object value) {
        if (value == null) return null;
        Map<?, ?> map = analyticsMap(value);
        return new ORAEventMeta(analyticsString(map.get("eventPath")),
                analyticsString(map.get("eventDescription")), analyticsString(map.get("eventType")),
                analyticsParameters(map.get("customParams")));
    }

    private static ORAEventMedia analyticsMedia(Object value) {
        Map<?, ?> map = analyticsMap(value);
        return new ORAEventMedia(analyticsString(map.get("mediaName")),
                analyticsString(map.get("mediaType")), analyticsString(map.get("mediaEventType")));
    }

    private static double analyticsSubTotal(Object value) {
        if (!(value instanceof Integer) && !(value instanceof Long) && !(value instanceof Double)) {
            throw new IllegalArgumentException("subTotal must be numeric");
        }
        double subTotal = ((Number) value).doubleValue();
        if (value instanceof Long && java.math.BigDecimal.valueOf((Long) value)
                .compareTo(new java.math.BigDecimal(subTotal)) != 0) {
            throw new IllegalArgumentException("subTotal cannot be represented exactly as an Android double");
        }
        return subTotal;
    }

    private static String analyticsRequiredString(Object value, String name) {
        if (!(value instanceof String)) throw new IllegalArgumentException(name + " must be a string");
        return (String) value;
    }

    private static ORAProduct analyticsProduct(Object value) {
        if (value == null) return null;
        Map<?, ?> map = analyticsMap(value);
        return new ORAProduct(analyticsRequiredString(map.get("type"), "type"), analyticsString(map.get("id")),
                analyticsString(map.get("sku")), analyticsString(map.get("name")),
                analyticsString(map.get("category")), analyticsString(map.get("brand")),
                analyticsInt(map.get("units")), analyticsSubTotal(map.get("subTotal")));
    }

    private static List<ORAProduct> analyticsProducts(Object value) {
        if (!(value instanceof List)) throw new IllegalArgumentException("products must be a list");
        List<ORAProduct> products = new ArrayList<>();
        for (Object item : (List<?>) value) {
            if (item == null) throw new IllegalArgumentException("Product must not be null");
            products.add(analyticsProduct(item));
        }
        return products;
    }

    private static ORAProductMeta analyticsProductMeta(Object value) {
        if (value == null) return null;
        Map<?, ?> map = analyticsMap(value);
        return new ORAProductMeta(analyticsRequiredString(map.get("type"), "type"),
                analyticsStrings(map.get("productSubTotal")), analyticsStrings(map.get("productUnit")),
                analyticsStrings(map.get("productId")), analyticsStrings(map.get("productSku")),
                analyticsStrings(map.get("productName")), analyticsStrings(map.get("productCategory")),
                analyticsStrings(map.get("productBrand")));
    }

    private static ORAVideoMeta analyticsVideoMeta(Object value) {
        if (value == null) throw new IllegalArgumentException("videoMeta must not be null");
        Map<?, ?> map = analyticsMap(value);
        ORAVideoMeta.ORAVideoMetaBuilder builder = new ORAVideoMeta.ORAVideoMetaBuilder(
                analyticsString(map.get("clipName")), analyticsString(map.get("clipType")));
        if (map.containsKey("clipTitle")) builder.clipTitle(analyticsString(map.get("clipTitle")));
        if (map.containsKey("clipDurationInSeconds")) builder.clipDurationInSeconds(analyticsString(map.get("clipDurationInSeconds")));
        if (map.containsKey("clipDurationInMinutes")) builder.clipDurationInMinutes(analyticsString(map.get("clipDurationInMinutes")));
        if (map.containsKey("clipCurrentDurationInSeconds")) builder.clipCurrentDurationInSeconds(analyticsString(map.get("clipCurrentDurationInSeconds")));
        if (map.containsKey("clipCurrentDurationInMinutes")) builder.clipCurrentDurationInMinutes(analyticsString(map.get("clipCurrentDurationInMinutes")));
        if (map.containsKey("clipPercentage")) builder.clipPercentage(analyticsString(map.get("clipPercentage")));
        if (map.containsKey("clipExtension")) builder.clipExtension(analyticsString(map.get("clipExtension")));
        if (map.containsKey("clipProvider")) builder.clipProvider(analyticsString(map.get("clipProvider")));
        if (map.containsKey("clipSource")) builder.clipSource(analyticsString(map.get("clipSource")));
        if (map.containsKey("clipVolume")) builder.clipVolume(analyticsString(map.get("clipVolume")));
        if (map.containsKey("playerResolution")) builder.playerResolution(analyticsString(map.get("playerResolution")));
        if (map.containsKey("clipResolution")) builder.clipResolution(analyticsString(map.get("clipResolution")));
        if (map.containsKey("clipScreenMode")) builder.clipScreenMode(analyticsString(map.get("clipScreenMode")));
        if (map.containsKey("clipDurationBasedOnBins")) builder.clipDurationBasedOnBins(analyticsString(map.get("clipDurationBasedOnBins")));
        return builder.build();
    }

    private void analyticsTriggerApplicationStartEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerApplicationStartEvent(analyticsString(call.argument("applicationName")), analyticsParameters(call.argument("customData"))));
    }

    private void analyticsTriggerApplicationEnterBackgroundEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerApplicationEnterBackgroundEvent(analyticsString(call.argument("applicationName")), analyticsParameters(call.argument("customData"))));
    }

    private void analyticsTriggerApplicationEnterForegroundEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerApplicationEnterForegroundEvent(analyticsString(call.argument("applicationName")), analyticsParameters(call.argument("customData"))));
    }

    private void analyticsTriggerApplicationTerminateEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerApplicationTerminateEvent(analyticsString(call.argument("applicationName")), analyticsParameters(call.argument("customData"))));
    }

    private void analyticsTriggerApplicationErrorEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerApplicationErrorEvent(analyticsString(call.argument("applicationName")), analyticsString(call.argument("errorMessage")), analyticsParameters(call.argument("customData"))));
    }

    private void analyticsTriggerActivityStartEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerActivityStartEvent(analyticsString(call.argument("activityName")), analyticsParameters(call.argument("customData"))));
    }

    private void analyticsTriggerFragmentStartEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerFragmentStartEvent(analyticsString(call.argument("activityName")), analyticsString(call.argument("fragmentName")), analyticsParameters(call.argument("customData"))));
    }

    private void analyticsTriggerActivityResumeEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerActivityResumeEvent(analyticsString(call.argument("activityName")), analyticsParameters(call.argument("customData"))));
    }

    private void analyticsTriggerFragmentResumeEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerFragmentResumeEvent(analyticsString(call.argument("activityName")), analyticsString(call.argument("fragmentName")), analyticsParameters(call.argument("customData"))));
    }

    private void analyticsTriggerActivityPauseEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerActivityPauseEvent(analyticsString(call.argument("activityName")), analyticsParameters(call.argument("customData"))));
    }

    private void analyticsTriggerFragmentPauseEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerFragmentPauseEvent(analyticsString(call.argument("activityName")), analyticsString(call.argument("fragmentName")), analyticsParameters(call.argument("customData"))));
    }

    private void analyticsTriggerActivityStopEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerActivityStopEvent(analyticsString(call.argument("activityName")), analyticsParameters(call.argument("customData"))));
    }

    private void analyticsTriggerFragmentStopEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerFragmentStopEvent(analyticsString(call.argument("activityName")), analyticsString(call.argument("fragmentName")), analyticsParameters(call.argument("customData"))));
    }

    private void analyticsTriggerAdClick(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerAdClick(analyticsString(call.argument("adName")), analyticsParameters(call.argument("customParams"))));
    }

    private void analyticsTriggerConversion(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerConversion(analyticsString(call.argument("conversionName")), analyticsParameters(call.argument("customParams"))));
    }

    private void analyticsTriggerScreenView(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerScreenView(analyticsString(call.argument("screenName")), analyticsString(call.argument("screenId")), analyticsParameters(call.argument("customParams"))));
    }

    private void analyticsTriggerContentView(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerContentView(analyticsString(call.argument("contentName")), analyticsString(call.argument("contentId")), analyticsParameters(call.argument("customParams"))));
    }

    private void analyticsTriggerButtonClick(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerButtonClick(analyticsString(call.argument("buttonName")), analyticsString(call.argument("buttonId")), analyticsParameters(call.argument("customParams"))));
    }

    private void analyticsTriggerMediaEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerMediaEvent(analyticsString(call.argument("mediaName")), analyticsString(call.argument("mediaType")), analyticsString(call.argument("mediaEventType")), analyticsParameters(call.argument("customParams"))));
    }

    private void analyticsTriggerMediaEventWithMeta(MethodCall call, Result result) {
        analyticsCollector(result, collector -> {
            ORAEventMedia media = analyticsMedia(call.argument("media"));
            return collector.triggerMediaEvent(media.getMediaName(), media.getMediaType(),
                    media.getMediaEventType(), analyticsParameters(call.argument("customParams")));
        });
    }

    private void analyticsTriggerNotificationEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerNotificationEvent(analyticsString(call.argument("activityName")), analyticsString(call.argument("notificationMessage")), analyticsParameters(call.argument("customData"))));
    }

    private void analyticsTriggerAdImpression(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerAdImpression(analyticsStrings(call.argument("adNames")), analyticsParameters(call.argument("customParams"))));
    }

    private void analyticsTriggerSearch(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerSearch(analyticsString(call.argument("searchPhrase")), analyticsInt(call.argument("searchResult")), analyticsParameters(call.argument("customParams"))));
    }

    private void analyticsTriggerEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerEvent(analyticsString(call.argument("eventName")), analyticsParameters(call.argument("customParams"))));
    }

    private void analyticsTriggerEventImmediately(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerEventImmediately(getCoreCollectorEvent(call)));
    }

    private void analyticsTriggerProductEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerProductEvent(analyticsProduct(call.argument("product")), analyticsParameters(call.argument("customParams"))));
    }

    private void analyticsTriggerProductEventWithMeta(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerProductEvent(analyticsEventMeta(call.argument("eventMeta")), analyticsString(call.argument("contentGroup")), analyticsProductMeta(call.argument("productMeta"))));
    }

    private void analyticsTriggerCartEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerCartEvent(analyticsProducts(call.argument("products")), analyticsString(call.argument("invoiceNumber")), analyticsParameters(call.argument("customParams"))));
    }

    private void analyticsTriggerDragAndDropEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerDragAndDropEvent(analyticsEventMeta(call.argument("eventMeta"))));
    }

    private void analyticsTriggerVideoLoadEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerVideoLoadEvent(analyticsEventMeta(call.argument("eventMeta")), analyticsVideoMeta(call.argument("videoMeta"))));
    }

    private void analyticsTriggerVideoLoadMetaEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerVideoLoadMetaEvent(analyticsEventMeta(call.argument("eventMeta")), analyticsVideoMeta(call.argument("videoMeta"))));
    }

    private void analyticsTriggerVideoPlayEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerVideoPlayEvent(analyticsEventMeta(call.argument("eventMeta")), analyticsVideoMeta(call.argument("videoMeta"))));
    }

    private void analyticsTriggerVideoResumeEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerVideoResumeEvent(analyticsEventMeta(call.argument("eventMeta")), analyticsVideoMeta(call.argument("videoMeta"))));
    }

    private void analyticsTriggerVideoPauseEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerVideoPauseEvent(analyticsEventMeta(call.argument("eventMeta")), analyticsVideoMeta(call.argument("videoMeta"))));
    }

    private void analyticsTriggerVideoSeekEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerVideoSeekEvent(analyticsEventMeta(call.argument("eventMeta")), analyticsVideoMeta(call.argument("videoMeta"))));
    }

    private void analyticsTriggerVideoCompletionEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerVideoCompletionEvent(analyticsEventMeta(call.argument("eventMeta")), analyticsVideoMeta(call.argument("videoMeta"))));
    }

    private void analyticsTriggerVideoVolumeChangeEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerVideoVolumeChangeEvent(analyticsEventMeta(call.argument("eventMeta")), analyticsVideoMeta(call.argument("videoMeta"))));
    }

    private void analyticsTriggerVideoQuartileEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerVideoQuartileEvent(analyticsEventMeta(call.argument("eventMeta")), analyticsVideoMeta(call.argument("videoMeta"))));
    }

    private void analyticsTriggerVideoBeaconEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerVideoBeaconEvent(analyticsEventMeta(call.argument("eventMeta")), analyticsVideoMeta(call.argument("videoMeta"))));
    }

    private void analyticsTriggerVideoErrorEvent(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.triggerVideoErrorEvent(analyticsEventMeta(call.argument("eventMeta")), analyticsVideoMeta(call.argument("videoMeta"))));
    }

    private void analyticsSetUserParameter(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.setUserParameter(
                analyticsString(call.argument("key")), analyticsString(call.argument("value"))));
    }

    private void analyticsSetUserParameters(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.setUserParameters(
                analyticsParameters(call.argument("parameters"))));
    }

    private void analyticsGetSettingValue(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.getSettingValue(
                analyticsString(call.argument("key"))));
    }

    private void analyticsSetSetting(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.setSetting(
                getDataContainerString(call, "key"), getDataContainerString(call, "value"),
                collectorPersist(call)));
    }

    private void analyticsAppendSessionParamsToUrl(MethodCall call, Result result) {
        analyticsCollector(result, collector -> collector.appendSessionParamsToUrl(
                analyticsString(call.argument("url"))));
    }

    private void analyticsAppendSessionParamsToUrlAsync(MethodCall call, Result result) {
        analyticsCollector(result, collector -> {
            java.util.concurrent.Future<String> future = collector.appendSessionParamsToUrlAsync(
                    analyticsString(call.argument("url")));
            return future == null ? null : future.get();
        });
    }

    private void analyticsOpenUrl(MethodCall call, Result result) {
        result.error("unsupported_operation", "openUrl requires Android Activity integration", null);
    }

    private void analyticsSetSessionInfo(MethodCall call, Result result) {
        result.error("unsupported_operation", "setSessionInfo requires Android Activity integration", null);
    }

    private void analyticsEnableORAInWebView(MethodCall call, Result result) {
        result.error("unsupported_operation", "enableORAInWebView requires a native Android WebView", null);
    }

    private ORABaseDataContainer getDataContainer(MethodCall call) {
        String container = call.argument("container");
        if ("core".equals(container)) {
            return new ORACoreDataContainer(mContext);
        } else if ("infinity".equals(container)) {
            return new ORAInfinityDataContainer(mContext);
        }
        throw new IllegalArgumentException("Unknown data container");
    }

    private String getDataContainerString(MethodCall call, String argument) {
        Object value = call.argument(argument);
        if (!(value instanceof String)) {
            throw new IllegalArgumentException(argument + " must be a string");
        }
        return (String) value;
    }

    private void getDataContainerModuleID(MethodCall call, Result result) {
        try {
            result.success(getDataContainer(call).getModuleID());
        } catch (Exception e) {
            result.error(e.getClass().getSimpleName(), e.getMessage(), null);
        }
    }

    private Map<String, String> dataContainerSettingMetadata(IORAConfigSetting setting) {
        Map<String, String> config = new HashMap<>();
        config.put("keyName", setting.keyName());
        config.put("keyDescription", setting.keyDescription());
        config.put("configType", ((ORAConfigSettings) setting).getConfigType());
        config.put("defaultValue", setting.getDefault(mContext));
        return config;
    }

    private void getDataContainerSettings(MethodCall call, Result result) {
        try {
            ORABaseDataContainer container = getDataContainer(call);
            ORAConfigSettings[] settings = "ORACORE".equals(container.getModuleID())
                    ? ORABaseConfigSettings.values() : ORAInfinityConfigSettings.values();
            List<Map<String, String>> configs = new ArrayList<>();
            for (ORAConfigSettings setting : settings) {
                configs.add(dataContainerSettingMetadata(setting));
            }
            result.success(configs);
        } catch (Exception e) {
            result.error(e.getClass().getSimpleName(), e.getMessage(), null);
        }
    }

    private void validateDataContainerSetting(MethodCall call, Result result) {
        try {
            IORAConfigSetting setting = getDataContainer(call).getConfig(
                    getDataContainerString(call, "key"));
            if (setting == null) throw new IllegalArgumentException("Unknown configuration key");
            result.success(setting.isValid(getDataContainerString(call, "value")));
        } catch (Exception e) {
            result.error(e.getClass().getSimpleName(), e.getMessage(), null);
        }
    }

    private void getDataContainerConfig(MethodCall call, Result result) {
        try {
            IORAConfigSetting setting = getDataContainer(call).getConfig(
                    getDataContainerString(call, "key"));
            if (setting == null) {
                result.success(null);
                return;
            }
            result.success(dataContainerSettingMetadata(setting));
        } catch (Exception e) {
            result.error(e.getClass().getSimpleName(), e.getMessage(), null);
        }
    }

    private void getDataContainerValue(MethodCall call, Result result) {
        try {
            ORABaseDataContainer container = getDataContainer(call);
            IORAConfigSetting setting = container.getConfig(getDataContainerString(call, "key"));
            result.success(container.getValue(setting));
        } catch (Exception e) {
            result.error(e.getClass().getSimpleName(), e.getMessage(), null);
        }
    }

    private void putDataContainerValue(MethodCall call, Result result) {
        try {
            ORABaseDataContainer container = getDataContainer(call);
            IORAConfigSetting setting = container.getConfig(getDataContainerString(call, "key"));
            if (container instanceof ORAInfinityDataContainer) getAnalyticsCollector(mContext);
            else getCoreCollector(mContext);
            result.success(container.putValue(setting, getDataContainerString(call, "value")));
        } catch (Exception e) {
            result.error(e.getClass().getSimpleName(), e.getMessage(), null);
        }
    }

    private void loadDataContainerFromConfigFile(MethodCall call, Result result) {
        try {
            ORABaseDataContainer container = getDataContainer(call);
            if (container instanceof ORAInfinityDataContainer) getAnalyticsCollector(mContext);
            else getCoreCollector(mContext);
            container.loadFromConfigFile();
            result.success(null);
        } catch (Exception e) {
            result.error(e.getClass().getSimpleName(), e.getMessage(), null);
        }
    }

    private static int infinityLogLevel(String level) {
        switch (level) {
            case "NONE": return ORALogger.NONE;
            case "VERBOSE": return ORALogger.VERBOSE;
            case "DEBUG": return ORALogger.DEBUG;
            case "INFO": return ORALogger.INFO;
            case "WARN": return ORALogger.WARN;
            case "ERROR": return ORALogger.ERROR;
            default: throw new IllegalArgumentException("Unknown Infinity log level");
        }
    }

    private void oraLoggerSetLogLevel(MethodCall call, Result result) {
        try {
            ORALogger.setLogLevel(infinityLogLevel(getDataContainerString(call, "level")));
            result.success(null);
        } catch (Exception e) {
            result.error(e.getClass().getSimpleName(), e.getMessage(), null);
        }
    }

    private void oraLoggerVerbose(MethodCall call, Result result) {
        oraLoggerLog(call, result);
    }

    private void oraLoggerDebug(MethodCall call, Result result) {
        oraLoggerLog(call, result);
    }

    private void oraLoggerInfo(MethodCall call, Result result) {
        oraLoggerLog(call, result);
    }

    private void oraLoggerWarn(MethodCall call, Result result) {
        oraLoggerLog(call, result);
    }

    private void oraLoggerError(MethodCall call, Result result) {
        oraLoggerLog(call, result);
    }

    private void oraLoggerLog(MethodCall call, Result result) {
        try {
            String tag = getDataContainerString(call, "tag");
            String message = getDataContainerString(call, "message");
            switch (call.method) {
                case "oraLoggerVerbose": ORALogger.v(tag, message); break;
                case "oraLoggerDebug": ORALogger.d(tag, message); break;
                case "oraLoggerInfo": ORALogger.i(tag, message); break;
                case "oraLoggerWarn": ORALogger.w(tag, message); break;
                case "oraLoggerError": ORALogger.e(tag, message); break;
                default: throw new IllegalArgumentException("Unknown Infinity logging operation");
            }
            result.success(null);
        } catch (Exception e) {
            result.error(e.getClass().getSimpleName(), e.getMessage(), null);
        }
    }

    private void excludeUserIdFromUBI(MethodCall call, Result result) {
        referenceOperation(call, result);
    }

    private void getExcludeUserIdFromUBI(MethodCall call, Result result) {
        referenceOperation(call, result);
    }

    private void setReferences(MethodCall call, Result result) {
        referenceOperation(call, result);
    }

    private void setReference(MethodCall call, Result result) {
        referenceOperation(call, result);
    }

    private void removeReference(MethodCall call, Result result) {
        referenceOperation(call, result);
    }

    private void removeAllReferences(MethodCall call, Result result) {
        referenceOperation(call, result);
    }

    private void setCurrentActiveReference(MethodCall call, Result result) {
        referenceOperation(call, result);
    }

    private void getCurrentActiveReference(MethodCall call, Result result) {
        referenceOperation(call, result);
    }

    private void referenceOperation(MethodCall call, Result result) {
        try {
            switch (call.method) {
                case "excludeUserIdFromUBI":
                    if (!(call.arguments instanceof Boolean)) {
                        throw new IllegalArgumentException("excludeUserId must be a boolean");
                    }
                    PushIOManager.class.getMethod("excludeUserIdFromUBI", boolean.class)
                            .invoke(mPushIOManager, (Boolean) call.arguments);
                    break;
                case "getExcludeUserIdFromUBI":
                    result.success(PushIOManager.class.getMethod("getExcludeUserIdFromUBI")
                            .invoke(mPushIOManager));
                    return;
                case "setReferences":
                    String[] references = analyticsStrings(call.argument("references"));
                    if (references == null) {
                        throw new IllegalArgumentException("references must be a list of strings");
                    }
                    PushIOManager.class.getMethod("setReferences", List.class, String.class)
                            .invoke(mPushIOManager, java.util.Arrays.asList(references),
                            getDataContainerString(call, "userId"));
                    break;
                case "setReference":
                    PushIOManager.class.getMethod("setReference", String.class, String.class)
                            .invoke(mPushIOManager, getDataContainerString(call, "reference"),
                            getDataContainerString(call, "userId"));
                    break;
                case "removeReference":
                case "setCurrentActiveReference":
                    if (!(call.arguments instanceof String)) {
                        throw new IllegalArgumentException("reference must be a string");
                    }
                    PushIOManager.class.getMethod(call.method, String.class)
                            .invoke(mPushIOManager, (String) call.arguments);
                    break;
                case "removeAllReferences":
                    PushIOManager.class.getMethod("removeAllReferences").invoke(mPushIOManager);
                    break;
                case "getCurrentActiveReference":
                    result.success(PushIOManager.class.getMethod("getCurrentActiveReference")
                            .invoke(mPushIOManager));
                    return;
                default:
                    throw new IllegalArgumentException("Unknown reference operation");
            }
            // Native mutations persist asynchronously without a public completion API.
            result.success(null);
        } catch (NoSuchMethodException e) {
            result.error("unsupported_operation", "This Android SDK does not support " + call.method, null);
        } catch (InvocationTargetException e) {
            Throwable cause = e.getCause() == null ? e : e.getCause();
            result.error(cause.getClass().getSimpleName(), cause.getMessage(), null);
        } catch (Exception e) {
            result.error(e.getClass().getSimpleName(), e.getMessage(), null);
        }
    }

    private void enableFileLogging(MethodCall call, Result result) {
        result.error("unsupported_operation", "The Android SDK has no public file-logging API", null);
    }

    private void shareSDKLogFile(MethodCall call, Result result) {
        result.error("unsupported_operation", "The Android SDK has no public log-sharing API", null);
    }

    private void setLogLevel(MethodCall call, Result result) {
        final int logLevel = call.arguments();
        PushIOManager.setLogLevel(logLevel);
        result.success(null);
    }

    private void setLoggingEnabled(MethodCall call, Result result) {
        final boolean isEnabled = call.arguments();

        PushIOManager.setLoggingEnabled(isEnabled);
        result.success(null);
    }

    private void overwriteApiKey(MethodCall call, Result result) {
        final String apiKey = call.arguments();

        mPushIOManager.overwriteApiKey(apiKey);
        result.success(null);
    }

    private void overwriteAccountToken(MethodCall call, Result result) {
        final String accountToken = call.arguments();

        mPushIOManager.overwriteAccountToken(accountToken);
        result.success(null);
    }

    private void configure(MethodCall call, final Result result) {
        final String configFileName = call.arguments();

        mPushIOManager.configure(configFileName, new PIOConfigurationListener() {
            @Override
            public void onSDKConfigured(Exception e) {
                if (e == null) {
                    result.success(null);
                } else {
                    result.error(e.getMessage(), null, null);
                }
            }
        });
    }

    private void registerApp(MethodCall call, final Result result) {
        boolean useLocation = false;
        if (call.arguments != null) {
            useLocation = call.arguments();
        }

        startRegistration(useLocation, null, result);
    }

    private void registerAppForPush(MethodCall call, final Result result) {

        boolean enablePushNotifications = true;
        if (call.hasArgument("enablePushNotifications")) {
            enablePushNotifications = call.argument("enablePushNotifications");
        }

        boolean useLocation = false;
        if (call.hasArgument("useLocation")) {
            useLocation = call.argument("useLocation");
        }

        startRegistration(useLocation, enablePushNotifications, result);
    }

    private void startRegistration(boolean useLocation, Boolean enablePushNotifications, final Result result) {
        if (registrationOwner != null) {
            result.error("registration_in_progress", "A registration is already in progress", null);
            return;
        }

        registrationOwner = this;
        registrationResult = result;
        registrationCancelled = false;
        try {
            mPushIOManager.registerPushIOListener(new PushIOListener() {
                @Override
                public void onPushIOSuccess() {
                    finishRegistration(result, true, null);
                }

                @Override
                public void onPushIOError(String errorReason) {
                    finishRegistration(result, false, errorReason);
                }
            });

            if (enablePushNotifications == null) {
                mPushIOManager.registerApp(useLocation);
            } else {
                mPushIOManager.registerApp(enablePushNotifications, useLocation);
            }
        } catch (Exception e) {
            finishRegistration(result, false, e.getMessage());
        }
    }

    private void finishRegistration(final Result result, final boolean success, final String errorReason) {
        mUIThreadHandler.post(new Runnable() {
            @Override
            public void run() {
                if (registrationOwner != PushIOManagerFlutterPlugin.this || registrationResult != result) {
                    return;
                }
                registrationResult = null;
                registrationOwner = null;
                mPushIOManager.registerPushIOListener(null);
                if (registrationCancelled) {
                    return;
                }
                if (success) {
                    result.success(null);
                } else {
                    result.error(errorReason == null ? "registration_failed" : errorReason, null, null);
                }
            }
        });
    }

    private void setMessageCenterEnabled(MethodCall call, Result result) {
        boolean isEnabled = call.arguments();

        PIOLogger.v("setMessageCenterEnabled called");

        mPushIOManager.setMessageCenterEnabled(isEnabled);

        result.success(null);
    }

    private void unregisterApp(MethodCall call, final Result result) {
        mPushIOManager.unregisterApp(new PIOListener() {
            @Override
            public void onSuccess() {
                result.success(null);
            }

            @Override
            public void onFailure(String errorReason) {
                result.error(errorReason, null, null);
            }
        });
    }

    private void getDeviceID(MethodCall call, Result result) {
        result.success(mPushIOManager.getDeviceId());
    }

    private void setDefaultSmallIcon(MethodCall call, Result result) {
        int resId = call.arguments();

        mPushIOManager.setDefaultSmallIcon(resId);

        result.success(null);
    }

    private void setDefaultLargeIcon(MethodCall call, Result result) {
        int resId = call.arguments();

        mPushIOManager.setDefaultLargeIcon(resId);

        result.success(null);
    }

    private void setNotificationSmallIcon(MethodCall call, Result result) {

        String resourceName = call.arguments();

        if (!TextUtils.isEmpty(resourceName)) {
            int resourceId = mContext.getResources().getIdentifier(
                    resourceName, "drawable", mContext.getPackageName());

            if (resourceId <= 0) {
                resourceId = mContext.getResources().getIdentifier(
                        resourceName, "mipmap", mContext.getPackageName());
            }

            if (resourceId > 0) {
                mPushIOManager.setDefaultSmallIcon(resourceId);
                result.success(null);
            } else {
                result.error("Resource not found", null, null);
            }
        } else {
            result.error("Invalid resource name", null, null);
        }
    }

    private void setNotificationLargeIcon(MethodCall call, Result result) {
        String resourceName = call.arguments();

        if (!TextUtils.isEmpty(resourceName)) {
            int resourceId = mContext.getResources().getIdentifier(
                    resourceName, "drawable", mContext.getPackageName());

            if (resourceId <= 0) {
                resourceId = mContext.getResources().getIdentifier(
                        resourceName, "mipmap", mContext.getPackageName());
            }

            if (resourceId > 0) {
                mPushIOManager.setDefaultLargeIcon(resourceId);
                result.success(null);
            } else {
                result.error("Resource not found", null, null);
            }
        } else {
            result.error("Invalid resource name", null, null);
        }
    }

    private void isMessageCenterEnabled(MethodCall call, Result result) {
        result.success(mPushIOManager.isMessageCenterEnabled());
    }

    private void fetchRichContentForMessage(MethodCall call, final Result result) {
        final String messageID = call.arguments();
        if (TextUtils.isEmpty(messageID)) {
            result.error("invalid_message_id", "Message ID must not be empty", null);
            return;
        }
        RichContentRequest request = new RichContentRequest(messageID, this, result);
        synchronized (richContentRequests) {
            if (richContentRequests.containsKey(messageID)) {
                result.error("rich_content_in_progress", "Rich content is already being fetched for this message", null);
                return;
            }
            richContentRequests.put(messageID, request);
        }
        try {
            mPushIOManager.fetchRichContentForMessage(messageID, request);
        } catch (PIOMCRichContentException | RuntimeException error) {
            finishRichContent(request, null, "rich_content_error", error.getMessage(), null);
        }
    }

    private static void finishRichContent(final RichContentRequest request, final Object response,
                                          final String errorCode, final String errorMessage, final String errorDetails) {
        final PushIOManagerFlutterPlugin owner = request.owner.get();
        if (owner == null) {
            synchronized (richContentRequests) {
                if (richContentRequests.get(request.messageID) == request) {
                    richContentRequests.remove(request.messageID);
                    request.result = null;
                }
            }
            return;
        }
        owner.mUIThreadHandler.post(new Runnable() {
            @Override
            public void run() {
                Result result;
                synchronized (richContentRequests) {
                    if (richContentRequests.get(request.messageID) != request) return;
                    richContentRequests.remove(request.messageID);
                    result = request.result;
                    request.result = null;
                }
                if (result == null || !owner.engineAttached || owner.channel != request.channel.get()) return;
                if (errorCode == null) {
                    result.success(response);
                } else {
                    result.error(errorCode, errorMessage, errorDetails);
                }
            }
        });
    }

    private void setInAppFetchEnabled(MethodCall call, Result result) {
        boolean isEnabled = call.arguments();

        mPushIOManager.setInAppFetchEnabled(isEnabled);

        result.success(null);
    }

    private void setCrashLoggingEnabled(MethodCall call, Result result) {
        boolean isEnabled = call.arguments();

        mPushIOManager.setCrashLoggingEnabled(isEnabled);

        result.success(null);
    }

    private void isCrashLoggingEnabled(MethodCall call, Result result) {
        result.success(mPushIOManager.isCrashLoggingEnabled());
    }

    private void setDeviceToken(MethodCall call, Result result) {
        final String deviceToken = call.arguments();

        mPushIOManager.setDeviceToken(deviceToken);
        result.success(null);
    }

    private void setMessageCenterBadgingEnabled(MethodCall call, Result result) {
        boolean isEnabled = call.arguments();

        mPushIOManager.setMessageCenterBadgingEnabled(isEnabled);

        result.success(null);
    }

    private void setBadgeCount(MethodCall call, final Result result) {

        int badgeCount = call.argument("badgeCount");

        boolean forceSetBadge = false;

        if (call.hasArgument("forceSetBadge")) {
            forceSetBadge = call.argument("forceSetBadge");
        }

        mPushIOManager.setBadgeCount(badgeCount, forceSetBadge, new PIOBadgeSyncListener() {
            @Override
            public void onBadgeSyncedSuccess(String response) {
                result.success(null);
            }

            @Override
            public void onBadgeSyncedFailure(String errorReason) {
                result.error(errorReason, null, null);
            }
        });
    }

    private void getBadgeCount(MethodCall call, Result result) {
        result.success(mPushIOManager.getBadgeCount());
    }

    private void resetBadgeCount(MethodCall call, final Result result) {
        boolean forceSetBadge = false;

        if (call.hasArgument("forceSetBadge")) {
            forceSetBadge = (Boolean) call.argument("forceSetBadge");
        }

        mPushIOManager.resetBadgeCount(forceSetBadge, new PIOBadgeSyncListener() {
            @Override
            public void onBadgeSyncedSuccess(String response) {
                result.success(null);
            }

            @Override
            public void onBadgeSyncedFailure(String errorReason) {
                result.error(errorReason, null, null);
            }
        });
    }

    private void resetMessageCenter(MethodCall call, Result result) {
        mPushIOManager.resetMessageCenter();
        result.success(null);
    }

    private void onMessageCenterViewVisible(MethodCall call, Result result) {
        try {
            mPushIOManager.onMessageCenterViewVisible();
            result.success(null);
        } catch (PIOMCMessageException e) {
            result.error(e.getMessage(), null, null);
        }
    }

    private void onMessageCenterViewFinish(MethodCall call, Result result) {
        try {
            mPushIOManager.onMessageCenterViewFinish();
            result.success(null);
        } catch (PIOMCMessageException e) {
            result.error(e.getMessage(), null, null);
        }
    }

    private void trackMessageCenterOpenEngagement(MethodCall call, Result result) {
        final String messageID = call.arguments();
        mPushIOManager.trackMessageCenterOpenEngagement(messageID);
        result.success(null);
    }

    private void trackMessageCenterDisplayEngagement(MethodCall call, Result result) {
        final String messageID = call.arguments();
        mPushIOManager.trackMessageCenterDisplayEngagement(messageID);
        result.success(null);
    }

    private void clearInAppMessages(MethodCall call, Result result) {
        mPushIOManager.clearInAppMessages();
        result.success(null);
    }

    private void clearInteractiveNotificationCategories(MethodCall call, Result result) {
        mPushIOManager.clearInteractiveNotificationCategories();
        result.success(null);
    }

    private void deleteInteractiveNotificationCategory(MethodCall call, Result result) {
        final String categoryID = call.arguments();

        mPushIOManager.deleteInteractiveNotificationCategory(categoryID);
        result.success(null);
    }

    private void getInteractiveNotificationCategory(MethodCall call, Result result) {
        final String categoryID = call.arguments();

        PIOInteractiveNotificationCategory notificationCategory = mPushIOManager
                .getInteractiveNotificationCategory(categoryID);

        if (notificationCategory != null) {
            Map<String, Object> notificationCategoryMap = PIOUtils.notificationCategoryToMap(notificationCategory);
            result.success(notificationCategoryMap);
        } else {
            result.error("Invalid Category ID", null, null);
        }
    }

    private void addInteractiveNotificationCategory(MethodCall call, Result result) {
        final Map<String, Object> notificationCategoryMap = call.arguments();

        PIOInteractiveNotificationCategory notificationCategory = notificationCategoryMap == null ? null
                : PIOUtils.notificationCategoryFromMap(notificationCategoryMap);

        if (notificationCategory == null || !mPushIOManager.addInteractiveNotificationCategory(notificationCategory)) {
            result.error("invalid_notification_category", "Notification category could not be saved", null);
            return;
        }

        result.success(null);
    }

    private void isResponsysPush(MethodCall call, Result result) {
        final Object src = call.hasArgument("rsys_src") ? call.argument("rsys_src") : null;
        result.success(src instanceof String && "orcl".equalsIgnoreCase((String) src));
    }

    private void handleMessage(MethodCall call, Result result) {
        Map<String, String> message = call.arguments();

        RemoteMessage remoteMessage = PIOUtils.remoteMessageFromMap(message);

        mPushIOManager.handleMessage(remoteMessage);

        result.success(null);
    }

    private void getExecuteRsysWebUrl(MethodCall call, Result result) {
        result.success(mPushIOManager.getExecuteRsysWebUrl());
    }

    private void getConversionUrl(MethodCall call, Result result) {
        result.success(mPushIOManager.getConversionUrl());
    }

    private void getRIAppId(MethodCall call, Result result) {
        result.success(mPushIOManager.getRIAppId());
    }

    private void getEngagementTimeStamp(MethodCall call, Result result) {
        result.success(mPushIOManager.getEngagementTimestamp());
    }

    private void getEngagementMaxAge(MethodCall call, Result result) {
        result.success(mPushIOManager.getEngagementMaxAge());
    }

    private void resetEngagementContext(MethodCall call, Result result) {
        mPushIOManager.resetEngagementContext();
        result.success(null);
    }

    private void setDelayRichPushDisplay(MethodCall call, Result result) {
        boolean isEnabled = call.arguments();
        mPushIOManager.delayRichPushDisplay(isEnabled);
        result.success(null);
    }

    private void showRichPushMessage(MethodCall call, Result result) {
        mPushIOManager.showRichPushMessage();
        result.success(null);
    }

    private void isRichPushDelaySet(MethodCall call, Result result) {
        result.success(mPushIOManager.isRichPushDelaySet());
    }

    private void trackConversionEvent(MethodCall call, final Result result) {
        Map<String, Object> conversionEventMap = call.arguments();
        if (conversionEventMap == null || TextUtils.isEmpty((String) conversionEventMap.get("orderId"))
                || conversionEventMap.get("orderTotal") == null) {
            result.error("invalid_conversion", "orderId and orderTotal are required", null);
            return;
        }

        mPushIOManager.trackConversionEvent(PIOUtils.conversionEventFromMap(conversionEventMap),
                new PIOConversionListener() {
                    @Override
                    public void onSuccess() {
                        result.success(null);
                    }

                    @Override
                    public void onFailure(Exception e) {
                        result.error(e.getMessage(), null, null);
                    }
                });
    }

    private boolean requireLocationSdk(Result result) {
        try {
            Class.forName("com.oracle.cx.mobile.location.OracleCXLocationManager", false, mContext.getClassLoader());
            return true;
        } catch (ClassNotFoundException e) {
            result.error("location_sdk_unavailable", "Include the optional Oracle CX Location SDK to report regions", null);
            return false;
        }
    }

    private void onGeoRegionEntered(MethodCall call, final Result result) {
        if (!requireLocationSdk(result)) {
            return;
        }
        Map<String, Object> regionMap = call.arguments();

        PIOGeoRegion region = PIOUtils.geoRegionFromMap(regionMap, PIORegionEventType.GEOFENCE_ENTRY);

        mPushIOManager.onGeoRegionEntered(region, new PIORegionCompletionListener() {
            @Override
            public void onRegionReported(String regionId, PIORegionEventType regionType, PIORegionException e) {
                if (e == null) {
                    Map<String, String> response = new HashMap<>();
                    response.put("regionID", regionId);
                    response.put("regionType", regionType.toString());
                    result.success(response);
                } else {
                    result.error("region_error", e.getErrorMessage(), e.getErrorDescription());
                }
            }
        });
    }

    private void onGeoRegionExited(MethodCall call, final Result result) {
        if (!requireLocationSdk(result)) {
            return;
        }
        Map<String, Object> regionMap = call.arguments();

        PIOGeoRegion region = PIOUtils.geoRegionFromMap(regionMap, PIORegionEventType.GEOFENCE_EXIT);

        mPushIOManager.onGeoRegionExited(region, new PIORegionCompletionListener() {
            @Override
            public void onRegionReported(String regionId, PIORegionEventType regionType, PIORegionException e) {
                if (e == null) {
                    Map<String, String> response = new HashMap<>();
                    response.put("regionID", regionId);
                    response.put("regionType", regionType.toString());
                    result.success(response);
                } else {
                    result.error("region_error", e.getErrorMessage(), e.getErrorDescription());
                }
            }
        });
    }

    private void onBeaconRegionEntered(MethodCall call, final Result result) {
        if (!requireLocationSdk(result)) {
            return;
        }
        Map<String, Object> regionMap = call.arguments();

        PIOBeaconRegion region = PIOUtils.beaconRegionFromMap(regionMap, PIORegionEventType.BEACON_ENTRY);

        mPushIOManager.onBeaconRegionEntered(region, new PIORegionCompletionListener() {
            @Override
            public void onRegionReported(String regionId, PIORegionEventType regionType, PIORegionException e) {
                if (e == null) {
                    Map<String, String> response = new HashMap<>();
                    response.put("regionID", regionId);
                    response.put("regionType", regionType.toString());
                    result.success(response);
                } else {
                    result.error("region_error", e.getErrorMessage(), e.getErrorDescription());
                }
            }
        });
    }

    private void onBeaconRegionExited(MethodCall call, final Result result) {
        if (!requireLocationSdk(result)) {
            return;
        }
        Map<String, Object> regionMap = call.arguments();

        PIOBeaconRegion region = PIOUtils.beaconRegionFromMap(regionMap, PIORegionEventType.BEACON_EXIT);

        mPushIOManager.onBeaconRegionExited(region, new PIORegionCompletionListener() {
            @Override
            public void onRegionReported(String regionId, PIORegionEventType regionType, PIORegionException e) {
                if (e == null) {
                    Map<String, String> response = new HashMap<>();
                    response.put("regionID", regionId);
                    response.put("regionType", regionType.toString());
                    result.success(response);
                } else {
                    result.error("region_error", e.getErrorMessage(), e.getErrorDescription());
                }
            }
        });
    }

    private void setExecuteRsysWebUrl(MethodCall call, Result result) {
        boolean isEnabled = call.arguments();
        iamOwner = new WeakReference<>(isEnabled ? this : null);
        mPushIOManager.setExecuteRsysWebUrl(isEnabled, iamListener);
        result.success(null);
    }

    private static void notifyIAMUrlHandler(final Map<String, String> response) {
        final WeakReference<PushIOManagerFlutterPlugin> subscription = iamOwner;
        final PushIOManagerFlutterPlugin owner = subscription.get();
        if (owner != null) {
            owner.mUIThreadHandler.post(new Runnable() {
                @Override
                public void run() {
                    if (owner.engineAttached && iamOwner == subscription) {
                        owner.channel.invokeMethod("setIAMUrlResolveLinkHandler", response);
                    }
                }
            });
        }
    }

    private void setInterceptDeepLink(MethodCall call, Result result) {
        boolean isEnabled = call.arguments();
        PIOLogger.v("is Intercept DeepLink enabled: " + isEnabled);
        mPreferences.edit().putBoolean("handlePushDeepLink", isEnabled).commit();
        if (!isEnabled) {
            launchIntent = null;
        }
        PIOLogger.v("is Intercept DeepLink enabled done: " + mPreferences.getBoolean("handlePushDeepLink", false));
        result.success(null);
    }

    private void trackEmailConversion(Intent intent) {
        mPushIOManager.trackEmailConversion(intent, new PIODeepLinkListener() {
            public void onFailure(String reason) {
                Map<String, String> response = new HashMap<>();
                response.put("error", reason == null ? "Unable to resolve app-open link" : reason);
                mUIThreadHandler.post(() -> {
                    if (engineAttached) channel.invokeMethod("setAppOpenLinkHandler", response);
                });
            }

            @Override
            public void onDeepLinkReceived(final String deeplinkUrl, final String webLinkUrl) {
                Map<String, String> response = new HashMap<>();
                if (deeplinkUrl != null) {
                    response.put("deeplinkUrl", deeplinkUrl);
                }
                if (webLinkUrl != null) {
                    response.put("weblinkUrl", webLinkUrl);
                }

                mUIThreadHandler.post(new Runnable() {
                    @Override
                    public void run () {
                        channel.invokeMethod("setAppOpenLinkHandler", response);
                    }
                });
            }
        });
    }

    private void setInAppMessageBannerHeight(MethodCall call, Result result) {
        PIOLogger.v("FL sIAMBH Banner Height: " + call.arguments());
        final double bannerHeight = call.arguments();
        if (!Double.isFinite(bannerHeight) || bannerHeight < 100 || bannerHeight > 200
                || !mPushIOManager.setInAppMessageBannerHeight((int) bannerHeight)) {
            result.error("invalid_banner_height", "Banner height must be between 100 and 200", null);
            return;
        }
        result.success(null);
    }

    private void getInAppMessageBannerHeight(MethodCall call, Result result) {
        final float bannerHeight = (float) mPushIOManager.getInAppMessageBannerHeight();
        result.success(bannerHeight);
    }

    private void setStatusBarHiddenForIAMBannerInterstitial(MethodCall call, Result result) {
        final boolean isStatusBarHidden = call.arguments();
        mPushIOManager.setStatusBarHiddenForIAMBannerInterstitial(isStatusBarHidden);
        result.success(null);
    }

    private void isStatusBarHiddenForIAMBannerInterstitial(MethodCall call, Result result) {
        final boolean isStatusBarHidden = mPushIOManager.isStatusBarHiddenForIAMBannerInterstitial();
        result.success(isStatusBarHidden);
    }

    @Override
    public void onUpdate(final List<String> messages) {
        final MethodChannel targetChannel = channel;
        mUIThreadHandler.post(new Runnable() {
            @Override
            public void run() {
                if (engineAttached && channel == targetChannel) {
                    targetChannel.invokeMethod("onMessageCenterUpdate", TextUtils.join(", ", messages));
                }
            }
        });
    }

    private void setInAppCustomCloseButton(MethodCall call, Result result) {

        if (mActivity == null) {
            PIOLogger.v("FL sIACCB No Activity found to apply the custom button");
            result.error("no_activity", "No Activity found to apply the custom button", null);
            return;
        }

        final Map<String, Object> customButtonProperties = call.arguments();

        if (customButtonProperties == null || customButtonProperties.isEmpty()) {
            PIOLogger.v("FL sIACCB Custom button properties not found");
            result.error("invalid_button", "Custom button properties not found", null);
            return;
        }

        try {
            final String customButtonAsJsonStr = new JSONObject(customButtonProperties).toString();
            mPushIOManager.setInAppMessageCloseButton(mActivity,
                    PIOUtils.getButtonFromJson(mActivity, customButtonAsJsonStr));
        } catch (Exception e) {
            PIOLogger.v("FL sIACCB " + e.getMessage());
            result.error("invalid_button", e.getMessage(), null);
            return;
        }

        result.success(null);
    }
}
