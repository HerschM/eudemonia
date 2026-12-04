package org.hashilabs.eudaemonia

/**
 * Home-screen "Record & write" widget: microphone and pen together, two cells wide to start with.
 * A tap on the microphone starts or stops a capture through [EudaemoniaForegroundService]; the pen
 * opens [WriteNoteActivity]. The class (and so the component name) is the one widgets placed before
 * the Record and Write widgets existed belong to; keep it.
 */
class CaptureWidgetProvider : CaptureWidgetProviderBase(CaptureWidgetRenderState.Kind.BOTH)
