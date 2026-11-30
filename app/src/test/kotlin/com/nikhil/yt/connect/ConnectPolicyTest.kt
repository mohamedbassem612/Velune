package com.nikhil.yt.connect

import org.junit.Assert.*
import org.junit.Test

class ConnectPolicyTest {
    private val phone = "a".repeat(64)
    private val tv = "b".repeat(64)
    @Test fun discoveryNeverAuthorizesAnUnknownPeer() {
        assertFalse(ConnectPolicy.mayAuthenticate(false, false, tv, tv))
    }
    @Test fun replacementWithSameNameCannotUseOldPin() {
        assertFalse(ConnectPolicy.mayAuthenticate(true, false, tv, phone))
        assertFalse(ConnectPolicy.mayAuthenticate(false, true, tv, phone))
    }
    @Test fun trustedPeerReauthenticatesWithoutPairingWindow() {
        assertTrue(ConnectPolicy.mayAuthenticate(true, false, tv, tv))
    }
    @Test fun pairingWindowAllowsOnlyCandidateAuthenticationNotPersistedTrust() {
        assertTrue(ConnectPolicy.mayAuthenticate(false, true, tv, tv))
        assertFalse(ConnectPolicy.mayAuthenticate(false, false, tv, tv))
    }
    @Test fun codeMatchesAtBothEndsAndBindsBothKeysAndNonces() {
        val code = ConnectPolicy.pairingCode(phone, tv, "nonce-a", "nonce-b")
        assertEquals(code, ConnectPolicy.pairingCode(tv, phone, "nonce-b", "nonce-a"))
        assertNotEquals(code, ConnectPolicy.pairingCode(phone, tv, "old-nonce", "nonce-b"))
        assertNotEquals(code, ConnectPolicy.pairingCode("c".repeat(64), tv, "nonce-a", "nonce-b"))
    }
    @Test fun retryBackoffIsBounded() {
        assertEquals(1000L, ConnectPolicy.retryDelay(0, 0))
        assertEquals(2000L, ConnectPolicy.retryDelay(1, 0))
        assertEquals(30_000L, ConnectPolicy.retryDelay(100, 999))
    }
    @Test fun duplicateCommandCannotExecuteTwiceWithinTheWindow() {
        val commands = ConnectCommandWindow()
        assertTrue(commands.accept("command")); assertFalse(commands.accept("command"))
        assertTrue(commands.accept("another"))
    }

    @Test fun togetherBlocksConnectUntilExplicitEndEvenDuringAsyncStartup() {
        val mode = ConnectModeGate()
        assertTrue(mode.connectAllowed)
        mode.enterTogether()
        assertFalse(mode.connectAllowed)
        mode.enterTogether()
        assertFalse(mode.connectAllowed)
        mode.leaveTogether()
        assertTrue(mode.connectAllowed)
    }

    @Test fun meshRoutesRequireLanEndpointAndAnUnvisitedCertificateIdentity() {
        val visited = setOf(phone)
        for (host in listOf("192.168.1.104", "10.0.0.2", "172.16.0.8", "169.254.1.2", "127.0.0.1"))
            assertTrue(ConnectMeshRoute.accept(tv, host, 40277, visited))
        for (host in listOf("8.8.8.8", "172.32.0.1", "192.168.1.256", "computer.local", "192.168.1.-1", ""))
            assertFalse(ConnectMeshRoute.accept(tv, host, 40277, visited))
        assertFalse(ConnectMeshRoute.accept(phone, "192.168.1.104", 40277, visited))
        assertFalse(ConnectMeshRoute.accept("invalid", "192.168.1.104", 40277, visited))
        assertFalse(ConnectMeshRoute.accept(tv, "192.168.1.104", 0, visited))
        assertFalse(ConnectMeshRoute.accept(tv, "192.168.1.104", 65536, visited))
        assertFalse(ConnectMeshRoute.accept(tv, "192.168.1.104", 40277, (0..4).map { "$it".repeat(64) }.toSet()))
    }

    @Test fun commitmentBindsNonceToAuthenticatedIdentityBeforeReveal() {
        val commitment = ConnectPolicy.nonceCommitment(phone, "nonce-a")
        assertNotEquals(commitment, ConnectPolicy.nonceCommitment(phone, "nonce-b"))
        assertNotEquals(commitment, ConnectPolicy.nonceCommitment(tv, "nonce-a"))
        assertEquals(commitment, ConnectPolicy.nonceCommitment(phone, "nonce-a"))
    }
}
