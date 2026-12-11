package com.nikhil.yt.innertube.net

import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.assertThrows
import org.junit.Before
import org.junit.Test

class NetworkGateTest {

    @Before
    fun setUp() {
        NetworkGate.exemptLocalNetwork = false
        NetworkGate.install { NetworkState() }
    }

    @After
    fun tearDown() {
        NetworkGate.exemptLocalNetwork = false
        NetworkGate.install { NetworkState() }
    }

    @Test
    fun requireOnlineThrowsWhenManuallyOffline() {
        NetworkGate.install {
            NetworkState(manualOffline = true)
        }

        val exception = assertThrows(
            OfflineBlockedException::class.java
        ) {
            NetworkGate.requireOnline("example.com")
        }

        assertEquals(
            NetworkReach.MANUAL_OFFLINE,
            exception.reach
        )

        assertEquals("example.com", exception.host)
    }

    @Test
    fun requireOnlineThrowsWhenDeviceDisconnected() {
        NetworkGate.install {
            NetworkState(deviceOnline = false)
        }

        val exception = assertThrows(
            OfflineBlockedException::class.java
        ) {
            NetworkGate.requireOnline("example.com")
        }

        assertEquals(
            NetworkReach.NO_CONNECTION,
            exception.reach
        )
    }

    @Test
    fun requireOnlineDoesNotThrowWhenOnline() {
        NetworkGate.install {
            NetworkState(
                manualOffline = false,
                deviceOnline = true
            )
        }

        NetworkGate.requireOnline("example.com")
    }

    @Test
    fun localHostsAreNotExemptByDefault() {
        assertFalse(NetworkGate.isExempt("127.0.0.1"))
        assertFalse(NetworkGate.isExempt("localhost"))
        assertFalse(NetworkGate.isExempt("::1"))
        assertFalse(NetworkGate.isExempt("192.168.1.1"))
        assertFalse(NetworkGate.isExempt(null))
    }

    @Test
    fun localHostsAreExemptWhenEnabled() {
        NetworkGate.exemptLocalNetwork = true

        assertTrue(NetworkGate.isExempt("127.0.0.1"))
        assertTrue(NetworkGate.isExempt("localhost"))
        assertTrue(NetworkGate.isExempt("::1"))

        assertFalse(NetworkGate.isExempt("127.0.0.2"))
        assertFalse(NetworkGate.isExempt("192.168.1.1"))
        assertFalse(NetworkGate.isExempt("example.com"))
        assertFalse(NetworkGate.isExempt(null))
    }

    @Test
    fun localExemptionAllowsRequestWhileOffline() {
        NetworkGate.install {
            NetworkState(manualOffline = true)
        }

        NetworkGate.exemptLocalNetwork = true

        NetworkGate.requireOnline("localhost")
        NetworkGate.requireOnline("127.0.0.1")
        NetworkGate.requireOnline("::1")

        assertThrows(OfflineBlockedException::class.java) {
            NetworkGate.requireOnline("example.com")
        }
    }
}
