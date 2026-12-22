package dev.skypatch.sdk

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import org.json.JSONObject

/**
 * Simple 7-widget Jetpack Compose SDUI renderer matching `spec/sdui.schema.json`.
 */
@Composable
fun SkyPatchSduiView(
    node: JSONObject,
    featureFlags: Map<String, Boolean> = emptyMap(),
    onButtonClick: (JSONObject) -> Unit = {}
) {
    val flag = node.optString("visible_if_flag", "")
    if (flag.isNotEmpty() && featureFlags[flag] == false) return

    val type = node.optString("type", "")
    val text = node.optString("text", "")
    val subtitle = node.optString("subtitle", "")
    val children = node.optJSONArray("children")

    when (type) {
        "column" -> Column(
            modifier = Modifier.fillMaxWidth().padding(12.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            if (children != null) {
                for (i in 0 until children.length()) {
                    SkyPatchSduiView(children.getJSONObject(i), featureFlags, onButtonClick)
                }
            }
        }

        "row" -> Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            if (children != null) {
                for (i in 0 until children.length()) {
                    SkyPatchSduiView(children.getJSONObject(i), featureFlags, onButtonClick)
                }
            }
        }

        "text" -> Text(text = text, color = Color(0xFFF8FAFC))

        "image" -> Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(140.dp)
                .background(Color(0xFF334155), RoundedCornerShape(12.dp))
        )

        "button" -> Button(
            onClick = { onButtonClick(node) },
            colors = ButtonDefaults.buttonColors(
                containerColor = Color(0xFF06B6D4),
                contentColor = Color(0xFF0F172A)
            ),
            shape = RoundedCornerShape(10.dp)
        ) {
            Text(text = text.ifEmpty { "Action" }, fontWeight = FontWeight.SemiBold)
        }

        "card" -> Surface(
            color = Color(0xFF1E293B),
            shape = RoundedCornerShape(14.dp),
            modifier = Modifier.fillMaxWidth()
        ) {
            Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                if (children != null) {
                    for (i in 0 until children.length()) {
                        SkyPatchSduiView(children.getJSONObject(i), featureFlags, onButtonClick)
                    }
                }
            }
        }

        "banner" -> Surface(
            color = Color(0xFF1E293B),
            shape = RoundedCornerShape(12.dp),
            modifier = Modifier.fillMaxWidth()
        ) {
            Column(modifier = Modifier.padding(14.dp)) {
                Text(text = text, color = Color(0xFFF8FAFC), fontWeight = FontWeight.SemiBold)
                if (subtitle.isNotEmpty()) {
                    Spacer(Modifier.height(4.dp))
                    Text(text = subtitle, color = Color(0xFFCBD5E1))
                }
            }
        }
    }
}
