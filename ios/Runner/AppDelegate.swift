import Flutter
import StoreKit
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var billingHandler: StoreKitBillingHandler?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: StoreKitBillingHandler.channelName,
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    let handler = StoreKitBillingHandler(channel: channel)
    billingHandler = handler
    channel.setMethodCallHandler(handler.handle)
  }
}

private final class StoreKitBillingHandler {
  static let channelName = "trovara/billing"
  private static let proProductId = "trovara_pro"

  private let channel: FlutterMethodChannel
  private var updatesTask: Task<Void, Never>?

  init(channel: FlutterMethodChannel) {
    self.channel = channel
    updatesTask = Task.detached { [weak self] in
      for await verification in Transaction.updates {
        guard let self else { break }
        if case .verified(let transaction) = verification {
          await self.handleUpdatedTransaction(transaction)
        }
      }
    }
  }

  deinit {
    updatesTask?.cancel()
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "isAvailable":
      result(AppStore.canMakePayments)

    case "launchPurchaseFlow":
      guard
        let args = call.arguments as? [String: Any],
        let productId = args["productId"] as? String,
        !productId.isEmpty
      else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing productId", details: nil))
        return
      }
      Task { @MainActor in
        await launchPurchaseFlow(productId: productId, result: result)
      }

    case "restorePurchases":
      Task { @MainActor in
        await restorePurchases(result: result)
      }

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func handleUpdatedTransaction(_ transaction: Transaction) async {
    guard transaction.productID == Self.proProductId else {
      await transaction.finish()
      return
    }
    let status = transaction.revocationDate == nil ? "unlocked" : "locked"
    let delivered = await deliverEntitlementToDart(productId: transaction.productID, status: status)
    if delivered {
      await transaction.finish()
    }
  }

  @MainActor
  private func deliverEntitlementToDart(productId: String, status: String) async -> Bool {
    await withCheckedContinuation { continuation in
      channel.invokeMethod(
        "onEntitlementUpdated",
        arguments: ["productId": productId, "status": status]
      ) { response in
        if response is FlutterError || (response as? NSObject) === FlutterMethodNotImplemented {
          continuation.resume(returning: false)
        } else {
          continuation.resume(returning: true)
        }
      }
    }
  }

  @MainActor
  private func launchPurchaseFlow(productId: String, result: @escaping FlutterResult) async {
    guard AppStore.canMakePayments else {
      result("unavailable")
      return
    }
    do {
      let products = try await Product.products(for: [productId])
      guard let product = products.first else {
        result("unavailable")
        return
      }
      let purchaseResult = try await product.purchase()
      switch purchaseResult {
      case .success(let verification):
        switch verification {
        case .verified(let transaction):
          await transaction.finish()
          result("success")
        case .unverified:
          result(
            FlutterError(
              code: "UNVERIFIED",
              message: "Transaction verification failed",
              details: nil
            )
          )
        }
      case .userCancelled:
        result("cancelled")
      case .pending:
        result(
          FlutterError(
            code: "PURCHASE_PENDING",
            message: "Purchase is pending approval",
            details: nil
          )
        )
      @unknown default:
        result("unavailable")
      }
    } catch {
      result(
        FlutterError(
          code: "STOREKIT_ERROR",
          message: error.localizedDescription,
          details: nil
        )
      )
    }
  }

  @MainActor
  private func restorePurchases(result: @escaping FlutterResult) async {
    do {
      try await AppStore.sync()
      for await verification in Transaction.currentEntitlements {
        if case .verified(let transaction) = verification,
           transaction.productID == Self.proProductId,
           transaction.revocationDate == nil
        {
          result("success")
          return
        }
      }
      result(
        FlutterError(
          code: "NOT_FOUND",
          message: "No active Pro purchase found",
          details: nil
        )
      )
    } catch {
      result(
        FlutterError(
          code: "STOREKIT_RESTORE_ERROR",
          message: error.localizedDescription,
          details: nil
        )
      )
    }
  }
}
