package com.nikhil.yt.ui.component

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.expandVertically
import androidx.compose.animation.shrinkVertically
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.nikhil.yt.constants.NavigationResizeDurationMillis
import com.nikhil.yt.ui.screens.Screens

@Composable
fun MusicBottomNavigation(
    items: List<Screens>,
    currentRoute: String,
    pureBlack: Boolean,
    barHeight: Dp,
    compact: Boolean,
    bottomInset: Dp,
    onTabSelected: (Screens) -> Unit,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier = modifier.fillMaxWidth().height(barHeight + bottomInset)
            .background(if (pureBlack) androidx.compose.ui.graphics.Color.Black else MaterialTheme.colorScheme.surface)
            .padding(bottom = bottomInset).selectableGroup(),
    ) {
        items.forEach { item ->
            val selected = item.route == currentRoute ||
                (item == Screens.Search && currentRoute.startsWith("search/"))
            val baseIconSize = if (compact) 18.dp else 24.dp
            val iconSize by animateDpAsState(
                targetValue = baseIconSize + if (selected) 2.dp else 0.dp,
                animationSpec = tween(NavigationResizeDurationMillis),
                label = "navigation icon size",
            )
            val tint by animateColorAsState(
                if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                tween(NavigationResizeDurationMillis), label = "navigation selection",
            )
            Column(
                modifier = Modifier.weight(1f).fillMaxHeight()
                    .clip(RoundedCornerShape(24.dp))
                    .selectable(selected = selected, role = Role.Tab, onClick = { onTabSelected(item) }),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center,
            ) {
                Icon(
                    painterResource(if (selected) item.iconIdActive else item.iconIdInactive),
                    contentDescription = stringResource(item.titleId).takeIf { compact },
                    tint = tint, modifier = Modifier.size(iconSize),
                )
                AnimatedVisibility(
                    visible = !compact,
                    enter = expandVertically(tween(NavigationResizeDurationMillis)) + fadeIn(tween(100)),
                    exit = shrinkVertically(tween(NavigationResizeDurationMillis)) + fadeOut(tween(100)),
                ) {
                    Text(
                        stringResource(item.titleId),
                        modifier = Modifier.padding(top = 4.dp),
                        color = tint,
                        style = MaterialTheme.typography.labelMedium,
                        maxLines = 1,
                    )
                }
            }
        }
    }
}
