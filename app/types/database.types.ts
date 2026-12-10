export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type AccountType = 'bank' | 'ewallet' | 'cash' | 'pos'
export type CategoryType = 'income' | 'expense'
export type DebtType = 'payable' | 'receivable'
export type DebtStatus = 'open' | 'paid'
export type TransactionType =
  | 'income'
  | 'expense'
  | 'transfer'
  | 'debt_open'
  | 'debt_settlement'

export type Database = {
  public: {
    Tables: {
      accounts: {
        Row: {
          id: string
          user_id: string
          name: string
          type: AccountType
          initial_balance: number
          current_balance: number
          is_archived: boolean
          created_at: string
          updated_at: string
        }
        Insert: {
          id?: string
          user_id?: string
          name: string
          type: AccountType
          initial_balance?: number
          current_balance?: number
          is_archived?: boolean
          created_at?: string
          updated_at?: string
        }
        Update: {
          id?: string
          user_id?: string
          name?: string
          type?: AccountType
          initial_balance?: number
          current_balance?: number
          is_archived?: boolean
          created_at?: string
          updated_at?: string
        }
        Relationships: []
      }
      categories: {
        Row: {
          id: string
          user_id: string
          name: string
          type: CategoryType
          icon: string | null
          color: string | null
          is_system: boolean
          created_at: string
        }
        Insert: {
          id?: string
          user_id?: string
          name: string
          type: CategoryType
          icon?: string | null
          color?: string | null
          is_system?: boolean
          created_at?: string
        }
        Update: {
          id?: string
          user_id?: string
          name?: string
          type?: CategoryType
          icon?: string | null
          color?: string | null
          is_system?: boolean
          created_at?: string
        }
        Relationships: []
      }
      debts: {
        Row: {
          id: string
          user_id: string
          person_name: string
          type: DebtType
          total_amount: number
          remaining_amount: number
          due_date: string | null
          status: DebtStatus
          note: string | null
          created_at: string
          updated_at: string
        }
        Insert: {
          id?: string
          user_id?: string
          person_name: string
          type: DebtType
          total_amount: number
          remaining_amount: number
          due_date?: string | null
          status?: DebtStatus
          note?: string | null
          created_at?: string
          updated_at?: string
        }
        Update: {
          id?: string
          user_id?: string
          person_name?: string
          type?: DebtType
          total_amount?: number
          remaining_amount?: number
          due_date?: string | null
          status?: DebtStatus
          note?: string | null
          created_at?: string
          updated_at?: string
        }
        Relationships: []
      }
      transactions: {
        Row: {
          id: string
          user_id: string
          type: TransactionType
          amount: number
          account_id: string
          target_account_id: string | null
          category_id: string | null
          debt_id: string | null
          parent_transaction_id: string | null
          transaction_date: string
          note: string | null
          place: string | null
          created_at: string
        }
        Insert: {
          id?: string
          user_id?: string
          type: TransactionType
          amount: number
          account_id: string
          target_account_id?: string | null
          category_id?: string | null
          debt_id?: string | null
          parent_transaction_id?: string | null
          transaction_date?: string
          note?: string | null
          place?: string | null
          created_at?: string
        }
        Update: {
          id?: string
          user_id?: string
          type?: TransactionType
          amount?: number
          account_id?: string
          target_account_id?: string | null
          category_id?: string | null
          debt_id?: string | null
          parent_transaction_id?: string | null
          transaction_date?: string
          note?: string | null
          place?: string | null
          created_at?: string
        }
        Relationships: [
          {
            foreignKeyName: 'transactions_account_id_fkey'
            columns: ['account_id']
            isOneToOne: false
            referencedRelation: 'accounts'
            referencedColumns: ['id']
          },
          {
            foreignKeyName: 'transactions_target_account_id_fkey'
            columns: ['target_account_id']
            isOneToOne: false
            referencedRelation: 'accounts'
            referencedColumns: ['id']
          },
          {
            foreignKeyName: 'transactions_category_id_fkey'
            columns: ['category_id']
            isOneToOne: false
            referencedRelation: 'categories'
            referencedColumns: ['id']
          },
          {
            foreignKeyName: 'transactions_debt_id_fkey'
            columns: ['debt_id']
            isOneToOne: false
            referencedRelation: 'debts'
            referencedColumns: ['id']
          },
          {
            foreignKeyName: 'transactions_parent_transaction_id_fkey'
            columns: ['parent_transaction_id']
            isOneToOne: false
            referencedRelation: 'transactions'
            referencedColumns: ['id']
          },
        ]
      }
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      record_transaction: {
        Args: {
          p_type: TransactionType
          p_amount: number
          p_account_id: string
          p_target_account_id?: string | null
          p_category_id?: string | null
          p_fee_amount?: number
          p_fee_category_id?: string | null
          p_transaction_date?: string
          p_note?: string | null
          p_place?: string | null
        }
        Returns: string
      }
      create_debt: {
        Args: {
          p_person_name: string
          p_type: DebtType
          p_amount: number
          p_account_id?: string | null
          p_due_date?: string | null
          p_transaction_date?: string
          p_note?: string | null
        }
        Returns: string
      }
      settle_debt: {
        Args: {
          p_debt_id: string
          p_amount: number
          p_account_id: string
          p_transaction_date?: string
          p_note?: string | null
        }
        Returns: string
      }
      delete_transaction: {
        Args: {
          p_transaction_id: string
        }
        Returns: undefined
      }
      reconcile_account: {
        Args: {
          p_account_id: string
          p_actual_balance: number
          p_transaction_date?: string
          p_note?: string | null
        }
        Returns: string | null
      }
    }
    Enums: {
      account_type: AccountType
      category_type: CategoryType
      debt_type: DebtType
      debt_status: DebtStatus
      transaction_type: TransactionType
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
}

export type Tables<T extends keyof Database['public']['Tables']> =
  Database['public']['Tables'][T]['Row']
export type TablesInsert<T extends keyof Database['public']['Tables']> =
  Database['public']['Tables'][T]['Insert']
export type TablesUpdate<T extends keyof Database['public']['Tables']> =
  Database['public']['Tables'][T]['Update']
export type Enums<T extends keyof Database['public']['Enums']> =
  Database['public']['Enums'][T]

export type Account = Tables<'accounts'>
export type Category = Tables<'categories'>
export type Debt = Tables<'debts'>
export type Transaction = Tables<'transactions'>
