export interface QuickAddPreset {
  type?: 'expense' | 'income' | 'transfer'
  accountId?: string
}

export function useFinanceState() {
  const dataVersion = useState<number>('fintracko-data-version', () => 0)
  const isQuickAddOpen = useState<boolean>('fintracko-quick-add-open', () => false)
  const quickAddPreset = useState<QuickAddPreset | null>('fintracko-quick-add-preset', () => null)

  function notifyDataChanged() {
    dataVersion.value += 1
  }

  function openQuickAdd(preset?: QuickAddPreset) {
    quickAddPreset.value = preset ?? null
    isQuickAddOpen.value = true
  }

  function closeQuickAdd() {
    isQuickAddOpen.value = false
    quickAddPreset.value = null
  }

  return {
    dataVersion,
    isQuickAddOpen,
    quickAddPreset,
    notifyDataChanged,
    openQuickAdd,
    closeQuickAdd,
  }
}
