export type ToastVariant = 'success' | 'error' | 'info'

export interface ToastItem {
  id: number
  message: string
  variant: ToastVariant
}

let nextToastId = 1

export function useToast() {
  const toasts = useState<ToastItem[]>('fintracko-toasts', () => [])

  function dismiss(id: number) {
    toasts.value = toasts.value.filter(t => t.id !== id)
  }

  function show(message: string, variant: ToastVariant = 'info', durationMs = 3500) {
    const id = nextToastId++
    toasts.value = [...toasts.value, { id, message, variant }]

    if (durationMs > 0) {
      setTimeout(() => {
        dismiss(id)
      }, durationMs)
    }

    return id
  }

  function success(message: string, durationMs = 3000) {
    return show(message, 'success', durationMs)
  }

  function error(message: string, durationMs = 4500) {
    return show(message, 'error', durationMs)
  }

  function info(message: string, durationMs = 3000) {
    return show(message, 'info', durationMs)
  }

  return {
    toasts,
    show,
    success,
    error,
    info,
    dismiss,
  }
}
