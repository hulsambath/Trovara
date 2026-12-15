package com.trovara.app

import android.app.Activity
import android.os.Handler
import android.os.Looper
import com.android.billingclient.api.AcknowledgePurchaseParams
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingFlowParams
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.PurchasesUpdatedListener
import com.android.billingclient.api.QueryProductDetailsParams
import com.android.billingclient.api.QueryPurchasesParams
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Native `trovara/billing` handler backed by Google Play Billing Library.
 */
class PlayBillingHandler(
    private val activity: Activity,
    private val channel: MethodChannel,
) : MethodChannel.MethodCallHandler, PurchasesUpdatedListener {

    companion object {
        const val CHANNEL_NAME = "trovara/billing"
        private const val PRO_PRODUCT_ID = "trovara_pro"
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var pendingPurchaseResult: MethodChannel.Result? = null

    private val billingClient: BillingClient = BillingClient.newBuilder(activity)
        .setListener(this)
        .enablePendingPurchases(
            PendingPurchasesParams.newBuilder()
                .enableOneTimeProducts()
                .build(),
        )
        .build()

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isAvailable" -> handleIsAvailable(result)
            "launchPurchaseFlow" -> {
                val productId = call.argument<String>("productId")
                if (productId.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "Missing productId", null)
                } else {
                    handleLaunchPurchaseFlow(productId, result)
                }
            }
            "restorePurchases" -> handleRestorePurchases(result)
            else -> result.notImplemented()
        }
    }

    fun dispose() {
        pendingPurchaseResult = null
        if (billingClient.isReady) {
            billingClient.endConnection()
        }
    }

    private fun ensureConnected(onComplete: (Boolean) -> Unit) {
        if (billingClient.isReady) {
            onComplete(true)
            return
        }
        var settled = false
        billingClient.startConnection(
            object : BillingClientStateListener {
                override fun onBillingSetupFinished(billingResult: BillingResult) {
                    if (settled) return
                    settled = true
                    val ok = billingResult.responseCode == BillingClient.BillingResponseCode.OK
                    mainHandler.post { onComplete(ok) }
                }

                override fun onBillingServiceDisconnected() {
                    if (settled) return
                    settled = true
                    mainHandler.post { onComplete(false) }
                }
            },
        )
    }

    private fun handleIsAvailable(result: MethodChannel.Result) {
        ensureConnected { ready ->
            result.success(ready)
        }
    }

    private fun handleLaunchPurchaseFlow(productId: String, result: MethodChannel.Result) {
        if (pendingPurchaseResult != null) {
            result.error("PURCHASE_IN_PROGRESS", "A purchase is already in progress", null)
            return
        }

        ensureConnected { ready ->
            if (!ready) {
                result.success("unavailable")
                return@ensureConnected
            }

            val productList = listOf(
                QueryProductDetailsParams.Product.newBuilder()
                    .setProductId(productId)
                    .setProductType(BillingClient.ProductType.INAPP)
                    .build(),
            )
            val params = QueryProductDetailsParams.newBuilder()
                .setProductList(productList)
                .build()

            billingClient.queryProductDetailsAsync(params) { billingResult, productDetailsList ->
                mainHandler.post {
                    if (billingResult.responseCode != BillingClient.BillingResponseCode.OK ||
                        productDetailsList.isEmpty()
                    ) {
                        result.success("unavailable")
                        return@post
                    }

                    val productDetailsParams = BillingFlowParams.ProductDetailsParams.newBuilder()
                        .setProductDetails(productDetailsList.first())
                        .build()
                    val flowParams = BillingFlowParams.newBuilder()
                        .setProductDetailsParamsList(listOf(productDetailsParams))
                        .build()

                    pendingPurchaseResult = result
                    val launchResult = billingClient.launchBillingFlow(activity, flowParams)
                    if (launchResult.responseCode != BillingClient.BillingResponseCode.OK) {
                        val pending = pendingPurchaseResult
                        pendingPurchaseResult = null
                        deliverBillingCode(launchResult, pending)
                    }
                }
            }
        }
    }

    private fun handleRestorePurchases(result: MethodChannel.Result) {
        ensureConnected { ready ->
            if (!ready) {
                result.success("unavailable")
                return@ensureConnected
            }

            val params = QueryPurchasesParams.newBuilder()
                .setProductType(BillingClient.ProductType.INAPP)
                .build()

            billingClient.queryPurchasesAsync(params) { billingResult, purchases ->
                mainHandler.post {
                    if (billingResult.responseCode != BillingClient.BillingResponseCode.OK) {
                        deliverBillingCode(billingResult, result)
                        return@post
                    }

                    val activePro = purchases.firstOrNull { purchase ->
                        purchase.purchaseState == Purchase.PurchaseState.PURCHASED &&
                            purchase.products.contains(PRO_PRODUCT_ID)
                    }

                    if (activePro == null) {
                        result.error("NOT_FOUND", "No active Pro purchase found", null)
                    } else {
                        acknowledgeIfNeeded(activePro) { ackError ->
                            if (ackError == null) {
                                result.success("success")
                            } else {
                                deliverAcknowledgeError(ackError, result)
                            }
                        }
                    }
                }
            }
        }
    }

    override fun onPurchasesUpdated(billingResult: BillingResult, purchases: MutableList<Purchase>?) {
        mainHandler.post {
            val pending = pendingPurchaseResult
            pendingPurchaseResult = null

            if (billingResult.responseCode == BillingClient.BillingResponseCode.OK && purchases != null) {
                val purchased = purchases.firstOrNull {
                    it.purchaseState == Purchase.PurchaseState.PURCHASED &&
                        it.products.contains(PRO_PRODUCT_ID)
                }
                if (purchased != null) {
                    acknowledgeIfNeeded(purchased) { ackError ->
                        if (ackError == null) {
                            if (pending != null) {
                                pending.success("success")
                            } else {
                                channel.invokeMethod(
                                    "onEntitlementUpdated",
                                    mapOf("productId" to PRO_PRODUCT_ID, "status" to "unlocked"),
                                )
                            }
                        } else {
                            deliverAcknowledgeError(ackError, pending)
                        }
                    }
                } else {
                    pending?.error("PURCHASE_PENDING", "Purchase is pending approval", null)
                }
                return@post
            }

            if (pending != null) {
                deliverBillingCode(billingResult, pending)
            }
        }
    }

    private fun acknowledgeIfNeeded(purchase: Purchase, onResult: (BillingResult?) -> Unit) {
        if (purchase.isAcknowledged) {
            onResult(null)
            return
        }
        val params = AcknowledgePurchaseParams.newBuilder()
            .setPurchaseToken(purchase.purchaseToken)
            .build()
        billingClient.acknowledgePurchase(params) { ackResult ->
            mainHandler.post {
                if (ackResult.responseCode == BillingClient.BillingResponseCode.OK) {
                    onResult(null)
                } else {
                    onResult(ackResult)
                }
            }
        }
    }

    private fun deliverAcknowledgeError(ackResult: BillingResult, result: MethodChannel.Result?) {
        result?.error(
            "ACKNOWLEDGE_FAILED_${ackResult.responseCode}",
            ackResult.debugMessage.ifBlank {
                "Failed to acknowledge purchase (${ackResult.responseCode})"
            },
            null,
        )
    }

    private fun deliverBillingCode(billingResult: BillingResult, result: MethodChannel.Result?) {
        if (result == null) return
        when (billingResult.responseCode) {
            BillingClient.BillingResponseCode.USER_CANCELED -> result.success("cancelled")
            BillingClient.BillingResponseCode.ITEM_ALREADY_OWNED -> result.success("success")
            BillingClient.BillingResponseCode.BILLING_UNAVAILABLE,
            BillingClient.BillingResponseCode.SERVICE_UNAVAILABLE,
            BillingClient.BillingResponseCode.FEATURE_NOT_SUPPORTED,
            -> result.success("unavailable")
            else -> result.error(
                "BILLING_ERROR_${billingResult.responseCode}",
                billingResult.debugMessage.ifBlank { "Play Billing error (${billingResult.responseCode})" },
                null,
            )
        }
    }
}
