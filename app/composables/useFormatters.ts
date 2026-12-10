import type { AccountType, TransactionType } from '~/types/database.types'

const idrFormatter = new Intl.NumberFormat('id-ID', {
  minimumFractionDigits: 0,
  maximumFractionDigits: 0,
})

const dateFormatter = new Intl.DateTimeFormat('id-ID', {
  day: 'numeric',
  month: 'short',
  year: 'numeric',
})

const timeFormatter = new Intl.DateTimeFormat('id-ID', {
  hour: '2-digit',
  minute: '2-digit',
  hour12: false,
})

const dayHeaderFormatter = new Intl.DateTimeFormat('id-ID', {
  weekday: 'long',
  day: 'numeric',
  month: 'short',
  year: 'numeric',
})

const monthYearFormatter = new Intl.DateTimeFormat('id-ID', {
  month: 'long',
  year: 'numeric',
})

export function useFormatters() {
  function formatCurrency(amount: number | string | null | undefined): string {
    const numeric = typeof amount === 'string' ? Number(amount) : (amount ?? 0)
    if (!Number.isFinite(numeric)) {
      return 'Rp 0'
    }
    const sign = numeric < 0 ? '-' : ''
    return `${sign}Rp ${idrFormatter.format(Math.abs(Math.round(numeric)))}`
  }

  function formatNumberInput(raw: string): string {
    const digits = raw.replace(/\D/g, '')
    if (!digits) {
      return ''
    }
    const normalized = digits.replace(/^0+(?=\d)/, '')
    return idrFormatter.format(Number(normalized))
  }

  function parseNumberInput(formatted: string): number {
    const digits = formatted.replace(/\D/g, '')
    if (!digits) {
      return 0
    }
    return Number(digits)
  }

  function formatDate(iso: string): string {
    const date = new Date(iso)
    if (Number.isNaN(date.getTime())) {
      return '-'
    }
    return dateFormatter.format(date)
  }

  function formatTime(iso: string): string {
    const date = new Date(iso)
    if (Number.isNaN(date.getTime())) {
      return ''
    }
    return timeFormatter.format(date)
  }

  function formatDateTime(iso: string): string {
    const date = new Date(iso)
    if (Number.isNaN(date.getTime())) {
      return '-'
    }
    return `${dateFormatter.format(date)}, ${timeFormatter.format(date)}`
  }

  function formatDayHeader(iso: string): string {
    const date = new Date(iso)
    if (Number.isNaN(date.getTime())) {
      return '-'
    }
    return dayHeaderFormatter.format(date)
  }

  function formatMonthYear(year: number, monthIndex: number): string {
    return monthYearFormatter.format(new Date(year, monthIndex, 1))
  }

  function toLocalDateTimeInput(date: Date = new Date()): string {
    const pad = (n: number) => String(n).padStart(2, '0')
    const y = date.getFullYear()
    const m = pad(date.getMonth() + 1)
    const d = pad(date.getDate())
    const h = pad(date.getHours())
    const min = pad(date.getMinutes())
    return `${y}-${m}-${d}T${h}:${min}`
  }

  function isDateOverdue(dateStr: string | null | undefined): boolean {
    if (!dateStr) {
      return false
    }
    const today = new Date()
    today.setHours(0, 0, 0, 0)
    const target = new Date(`${dateStr}T00:00:00`)
    if (Number.isNaN(target.getTime())) {
      return false
    }
    return target.getTime() < today.getTime()
  }

  function getAccountTypeLabel(type: AccountType): string {
    const labels: Record<AccountType, string> = {
      bank: 'Bank',
      ewallet: 'E-Wallet',
      cash: 'Tunai',
      pos: 'Pos Tabungan',
    }
    return labels[type]
  }

  function getAccountTypeBadgeClass(type: AccountType): string {
    const classes: Record<AccountType, string> = {
      bank: 'bg-[#83CEE8] text-[#18181B] border-[#18181B]',
      ewallet: 'bg-[#A88BF5] text-[#18181B] border-[#18181B]',
      cash: 'bg-[#A6F48C] text-[#18181B] border-[#18181B]',
      pos: 'bg-[#FFCB77] text-[#18181B] border-[#18181B]',
    }
    return classes[type]
  }

  function getTransactionTypeLabel(type: TransactionType): string {
    const labels: Record<TransactionType, string> = {
      income: 'Pemasukan',
      expense: 'Pengeluaran',
      transfer: 'Transfer',
      debt_open: 'Catat Hutang/Piutang',
      debt_settlement: 'Bayar Hutang/Piutang',
    }
    return labels[type]
  }

  return {
    formatCurrency,
    formatNumberInput,
    parseNumberInput,
    formatDate,
    formatTime,
    formatDateTime,
    formatDayHeader,
    formatMonthYear,
    toLocalDateTimeInput,
    isDateOverdue,
    getAccountTypeLabel,
    getAccountTypeBadgeClass,
    getTransactionTypeLabel,
  }
}
