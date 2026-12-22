// Copy-to-clipboard for the landing page. The async Clipboard API only exists in a secure context
// (https or localhost), so over plain http, such as a phone opening a dev server by its network
// address, it is missing and the copy buttons would stay hidden, leaving the email address in a box
// that looks like a disabled field. Fall back to the legacy execCommand path, which still works there.

function hasClipboardApi () {
  return Boolean(navigator.clipboard && window.isSecureContext)
}

export function canCopy () {
  return hasClipboardApi() ||
    (typeof document.queryCommandSupported === 'function' && document.queryCommandSupported('copy'))
}

// Resolves once the text is on the clipboard and rejects if the browser refused.
export async function copyText (text) {
  if (hasClipboardApi()) {
    try {
      await navigator.clipboard.writeText(text)
      return
    } catch {
      // Permission or focus problem: try the legacy path before giving up.
    }
  }
  legacyCopy(text)
}

function legacyCopy (text) {
  const field = document.createElement('textarea')
  field.value = text
  field.setAttribute('readonly', '')
  field.setAttribute('aria-hidden', 'true')
  // 16px keeps iOS Safari from zooming in when the field takes focus.
  Object.assign(field.style, { position: 'fixed', top: '0', left: '0', opacity: '0', fontSize: '16px' })

  // While a modal <dialog> is open the rest of the document is inert, so the field has to live inside it.
  const host = document.querySelector('dialog[open]') || document.body
  const previous = document.activeElement
  host.appendChild(field)

  let copied = false
  try {
    field.focus({ preventScroll: true })
    field.select()
    field.setSelectionRange(0, text.length)
    copied = document.execCommand('copy')
  } finally {
    field.remove()
    if (previous && typeof previous.focus === 'function') previous.focus({ preventScroll: true })
  }
  if (!copied) throw new Error('The browser refused to copy')
}
