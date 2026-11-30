package com.example.xiaomi15_combo_lockscreen

import android.app.WallpaperManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.drawable.BitmapDrawable
import android.os.Build
import android.os.ParcelFileDescriptor
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity: FlutterActivity() {
    private val CHANNEL = "com.example.xiaomi15_combo_lockscreen/native"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getDataDir" -> {
                    result.success(applicationContext.filesDir.absolutePath)
                }
                "applyBothCardsToLockScreen" -> {
                    val budgetCardPath = call.argument<String>("budgetCardPath")
                    val vocabCardPath = call.argument<String>("vocabCardPath")
                    val bgPath = call.argument<String>("bgPath")
                    val budgetYRatio = call.argument<Double>("budgetYRatio") ?: 0.085
                    val vocabYRatio = call.argument<Double>("vocabYRatio") ?: 0.72
                    if (budgetCardPath != null && vocabCardPath != null) {
                        val res = compositeBothCardsToLockScreen(
                            budgetCardPath,
                            vocabCardPath,
                            bgPath,
                            budgetYRatio.toFloat(),
                            vocabYRatio.toFloat()
                        )
                        result.success(res)
                    } else {
                        result.error("INVALID", "Missing card image path", null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun getCurrentLockOrSystemWallpaper(): Bitmap? {
        val wm = WallpaperManager.getInstance(applicationContext)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            try {
                val pfd: ParcelFileDescriptor? = wm.getWallpaperFile(WallpaperManager.FLAG_LOCK)
                    ?: wm.getWallpaperFile(WallpaperManager.FLAG_SYSTEM)
                if (pfd != null) {
                    val bmp = BitmapFactory.decodeFileDescriptor(pfd.fileDescriptor)
                    pfd.close()
                    if (bmp != null) return bmp
                }
            } catch (_: Exception) {}
        }
        try {
            val d = wm.drawable
            if (d is BitmapDrawable && d.bitmap != null) {
                return d.bitmap
            }
        } catch (_: Exception) {}
        return null
    }

    private fun compositeBothCardsToLockScreen(
        budgetImagePath: String,
        vocabImagePath: String,
        customBgPath: String?,
        budgetYRatio: Float,
        vocabYRatio: Float
    ): Map<String, Any> {
        return try {
            val budgetFile = File(budgetImagePath)
            val vocabFile = File(vocabImagePath)
            if (!budgetFile.exists() || !vocabFile.exists()) {
                return mapOf("ok" to false, "msg" to "Không tìm thấy ảnh thẻ")
            }
            val budgetBmp = BitmapFactory.decodeFile(budgetFile.absolutePath)
                ?: return mapOf("ok" to false, "msg" to "Lỗi giải mã thẻ tài chính")
            val vocabBmp = BitmapFactory.decodeFile(vocabFile.absolutePath)
                ?: return mapOf("ok" to false, "msg" to "Lỗi giải mã thẻ từ vựng")

            val targetW = 1200
            val targetH = 2670

            var baseBmp: Bitmap? = null
            if (!customBgPath.isNullOrEmpty() && File(customBgPath).exists()) {
                baseBmp = BitmapFactory.decodeFile(customBgPath)
            }
            if (baseBmp == null) {
                baseBmp = getCurrentLockOrSystemWallpaper()
            }

            val output = Bitmap.createBitmap(targetW, targetH, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(output)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)

            if (baseBmp != null) {
                val scale = maxOf(
                    targetW.toFloat() / baseBmp.width.toFloat(),
                    targetH.toFloat() / baseBmp.height.toFloat()
                )
                val scaledW = baseBmp.width * scale
                val scaledH = baseBmp.height * scale
                val left = (targetW - scaledW) / 2f
                val top = (targetH - scaledH) / 2f
                canvas.drawBitmap(baseBmp, null, RectF(left, top, left + scaledW, top + scaledH), paint)
            } else {
                canvas.drawColor(0xFF0A0D14.toInt())
            }

            // 1. Bảng Tài chính cá nhân ở khoảng trống phía trên đồng hồ (760 x 520 px)
            val budgetW = 760f
            val budgetH = 520f
            val budgetLeft = (targetW - budgetW) / 2f
            val budgetTop = ((targetH - budgetH) * budgetYRatio).coerceIn(135f, 750f)
            canvas.drawBitmap(
                budgetBmp,
                null,
                RectF(budgetLeft, budgetTop, budgetLeft + budgetW, budgetTop + budgetH),
                paint
            )

            // 2. Bảng Từ vựng + mẫu câu ở vùng khung đỏ phía dưới (1120 x 850 px)
            val vocabW = 1120f
            val vocabH = 850f
            val vocabLeft = (targetW - vocabW) / 2f
            val vocabTop = ((targetH - vocabH) * vocabYRatio).coerceIn(1350f, targetH - vocabH - 180f)
            canvas.drawBitmap(
                vocabBmp,
                null,
                RectF(vocabLeft, vocabTop, vocabLeft + vocabW, vocabTop + vocabH),
                paint
            )

            val wm = WallpaperManager.getInstance(applicationContext)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                wm.setBitmap(output, null, true, WallpaperManager.FLAG_LOCK)
            } else {
                wm.setBitmap(output)
            }

            val usedOriginalBg = baseBmp != null
            mapOf(
                "ok" to true,
                "usedBg" to usedOriginalBg,
                "msg" to if (usedOriginalBg)
                    "Đã hiện đồng thời cả bảng Tài chính & Từ vựng lên màn hình khóa!"
                else
                    "Đã cập nhật cả 2 bảng (Chọn ảnh nền gốc nếu HyperOS ẩn nền cũ)"
            )
        } catch (e: Exception) {
            e.printStackTrace()
            mapOf("ok" to false, "msg" to "Lỗi: ${e.message}")
        }
    }
}
