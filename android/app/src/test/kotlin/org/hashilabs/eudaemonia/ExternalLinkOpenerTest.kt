package org.hashilabs.eudaemonia

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ExternalLinkOpenerTest {

    @Test
    fun `an https address is allowed`() {
        assertTrue(ExternalLinkOpener.isAllowed("https://hashilabs.org/eudae/privacy"))
    }

    @Test
    fun `anything that is not a complete https address is refused`() {
        assertFalse(ExternalLinkOpener.isAllowed(null))
        assertFalse(ExternalLinkOpener.isAllowed(""))
        assertFalse(ExternalLinkOpener.isAllowed("https://"))
        assertFalse(ExternalLinkOpener.isAllowed("http://hashilabs.org/eudae/privacy"))
        assertFalse(ExternalLinkOpener.isAllowed("file:///data/data/org.hashilabs.eudaemonia/app_flutter/default.isar"))
        assertFalse(ExternalLinkOpener.isAllowed("content://org.hashilabs.eudaemonia/notes"))
        assertFalse(ExternalLinkOpener.isAllowed("intent://hashilabs.org#Intent;scheme=https;end"))
        assertFalse(ExternalLinkOpener.isAllowed("https://hashilabs.org/eudae/privacy other"))
    }
}
