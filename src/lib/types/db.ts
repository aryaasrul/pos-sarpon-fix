export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  graphql_public: {
    Tables: {
      [_ in never]: never
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      graphql: {
        Args: {
          extensions?: Json
          operationName?: string
          query?: string
          variables?: Json
        }
        Returns: Json
      }
    }
    Enums: {
      [_ in never]: never
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
  public: {
    Tables: {
      bahan: {
        Row: {
          aktif: boolean
          ambang_stok: number | null
          catatan: string | null
          dibuat_pada: string
          id: number
          isbn: string | null
          jenis: string
          kelompok: string | null
          lacak_stok: boolean
          nama: string
          penulis: string | null
          proses: string | null
          roaster: string | null
          satuan: string
          tgl_roast: string | null
          tgl_terima: string | null
          varian_id: number | null
        }
        Insert: {
          aktif?: boolean
          ambang_stok?: number | null
          catatan?: string | null
          dibuat_pada?: string
          id?: never
          isbn?: string | null
          jenis: string
          kelompok?: string | null
          lacak_stok?: boolean
          nama: string
          penulis?: string | null
          proses?: string | null
          roaster?: string | null
          satuan: string
          tgl_roast?: string | null
          tgl_terima?: string | null
          varian_id?: number | null
        }
        Update: {
          aktif?: boolean
          ambang_stok?: number | null
          catatan?: string | null
          dibuat_pada?: string
          id?: never
          isbn?: string | null
          jenis?: string
          kelompok?: string | null
          lacak_stok?: boolean
          nama?: string
          penulis?: string | null
          proses?: string | null
          roaster?: string | null
          satuan?: string
          tgl_roast?: string | null
          tgl_terima?: string | null
          varian_id?: number | null
        }
        Relationships: []
      }
      bahan_harga: {
        Row: {
          bahan_id: number
          berlaku_dari: string
          catatan: string | null
          dibuat_pada: string
          harga_satuan: number
          id: number
        }
        Insert: {
          bahan_id: number
          berlaku_dari: string
          catatan?: string | null
          dibuat_pada?: string
          harga_satuan: number
          id?: never
        }
        Update: {
          bahan_id?: number
          berlaku_dari?: string
          catatan?: string | null
          dibuat_pada?: string
          harga_satuan?: number
          id?: never
        }
        Relationships: [
          {
            foreignKeyName: "bahan_harga_bahan_id_fkey"
            columns: ["bahan_id"]
            isOneToOne: false
            referencedRelation: "bahan"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "bahan_harga_bahan_id_fkey"
            columns: ["bahan_id"]
            isOneToOne: false
            referencedRelation: "v_buku"
            referencedColumns: ["bahan_id"]
          },
          {
            foreignKeyName: "bahan_harga_bahan_id_fkey"
            columns: ["bahan_id"]
            isOneToOne: false
            referencedRelation: "v_stok_bahan"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "bahan_harga_bahan_id_fkey"
            columns: ["bahan_id"]
            isOneToOne: false
            referencedRelation: "v_stok_menipis"
            referencedColumns: ["id"]
          },
        ]
      }
      bean_varian: {
        Row: {
          aktif: boolean
          dibuat_pada: string
          id: number
          jenis: string
          nama: string
        }
        Insert: {
          aktif?: boolean
          dibuat_pada?: string
          id?: never
          jenis: string
          nama: string
        }
        Update: {
          aktif?: boolean
          dibuat_pada?: string
          id?: never
          jenis?: string
          nama?: string
        }
        Relationships: []
      }
      kas_gerakan: {
        Row: {
          catatan: string | null
          dicatat_oleh: string | null
          id: number
          jumlah: number
          kategori_kode: string
          pasangan_id: number | null
          ref_id: number | null
          ref_tabel: string | null
          shift_id: number | null
          terjadi_pada: string
          wadah_id: number
        }
        Insert: {
          catatan?: string | null
          dicatat_oleh?: string | null
          id?: never
          jumlah: number
          kategori_kode: string
          pasangan_id?: number | null
          ref_id?: number | null
          ref_tabel?: string | null
          shift_id?: number | null
          terjadi_pada?: string
          wadah_id: number
        }
        Update: {
          catatan?: string | null
          dicatat_oleh?: string | null
          id?: never
          jumlah?: number
          kategori_kode?: string
          pasangan_id?: number | null
          ref_id?: number | null
          ref_tabel?: string | null
          shift_id?: number | null
          terjadi_pada?: string
          wadah_id?: number
        }
        Relationships: [
          {
            foreignKeyName: "kas_gerakan_dicatat_oleh_fkey"
            columns: ["dicatat_oleh"]
            isOneToOne: false
            referencedRelation: "pengguna"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "kas_gerakan_kategori_kode_fkey"
            columns: ["kategori_kode"]
            isOneToOne: false
            referencedRelation: "kas_kategori"
            referencedColumns: ["kode"]
          },
          {
            foreignKeyName: "kas_gerakan_pasangan_id_fkey"
            columns: ["pasangan_id"]
            isOneToOne: false
            referencedRelation: "kas_gerakan"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "kas_gerakan_shift_id_fkey"
            columns: ["shift_id"]
            isOneToOne: false
            referencedRelation: "shift"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "kas_gerakan_wadah_id_fkey"
            columns: ["wadah_id"]
            isOneToOne: false
            referencedRelation: "kas_wadah"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "kas_gerakan_wadah_id_fkey"
            columns: ["wadah_id"]
            isOneToOne: false
            referencedRelation: "v_saldo_kas"
            referencedColumns: ["id"]
          },
        ]
      }
      kas_kategori: {
        Row: {
          arah: string
          kode: string
          nama: string
          tipe_akun: string
        }
        Insert: {
          arah: string
          kode: string
          nama: string
          tipe_akun: string
        }
        Update: {
          arah?: string
          kode?: string
          nama?: string
          tipe_akun?: string
        }
        Relationships: []
      }
      kas_wadah: {
        Row: {
          aktif: boolean
          id: number
          jenis: string
          nama: string
        }
        Insert: {
          aktif?: boolean
          id?: never
          jenis: string
          nama: string
        }
        Update: {
          aktif?: boolean
          id?: never
          jenis?: string
          nama?: string
        }
        Relationships: []
      }
      menu_bean: {
        Row: {
          gram: number
          produk_id: number
          varian_id: number
        }
        Insert: {
          gram: number
          produk_id: number
          varian_id: number
        }
        Update: {
          gram?: number
          produk_id?: number
          varian_id?: number
        }
        Relationships: []
      }
      pengguna: {
        Row: {
          aktif: boolean
          id: string
          nama: string
          peran: string
        }
        Insert: {
          aktif?: boolean
          id: string
          nama: string
          peran?: string
        }
        Update: {
          aktif?: boolean
          id?: string
          nama?: string
          peran?: string
        }
        Relationships: []
      }
      produk: {
        Row: {
          aktif: boolean
          biaya_lain: number
          dibuat_pada: string
          harga_mode: string
          harga_tetap: number | null
          id: number
          kategori: string
          margin: number
          nama: string
          pembulatan: number
        }
        Insert: {
          aktif?: boolean
          biaya_lain?: number
          dibuat_pada?: string
          harga_mode?: string
          harga_tetap?: number | null
          id?: never
          kategori: string
          margin?: number
          nama: string
          pembulatan?: number
        }
        Update: {
          aktif?: boolean
          biaya_lain?: number
          dibuat_pada?: string
          harga_mode?: string
          harga_tetap?: number | null
          id?: never
          kategori?: string
          margin?: number
          nama?: string
          pembulatan?: number
        }
        Relationships: []
      }
      resep_baris: {
        Row: {
          bahan_id: number | null
          id: number
          jumlah: number
          peran: string
          resep_versi_id: number
        }
        Insert: {
          bahan_id?: number | null
          id?: never
          jumlah: number
          peran: string
          resep_versi_id: number
        }
        Update: {
          bahan_id?: number | null
          id?: never
          jumlah?: number
          peran?: string
          resep_versi_id?: number
        }
        Relationships: [
          {
            foreignKeyName: "resep_baris_bahan_id_fkey"
            columns: ["bahan_id"]
            isOneToOne: false
            referencedRelation: "bahan"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "resep_baris_bahan_id_fkey"
            columns: ["bahan_id"]
            isOneToOne: false
            referencedRelation: "v_buku"
            referencedColumns: ["bahan_id"]
          },
          {
            foreignKeyName: "resep_baris_bahan_id_fkey"
            columns: ["bahan_id"]
            isOneToOne: false
            referencedRelation: "v_stok_bahan"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "resep_baris_bahan_id_fkey"
            columns: ["bahan_id"]
            isOneToOne: false
            referencedRelation: "v_stok_menipis"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "resep_baris_resep_versi_id_fkey"
            columns: ["resep_versi_id"]
            isOneToOne: false
            referencedRelation: "resep_versi"
            referencedColumns: ["id"]
          },
        ]
      }
      resep_versi: {
        Row: {
          berlaku_dari: string
          catatan: string | null
          dibuat_oleh: string | null
          dibuat_pada: string
          id: number
          produk_id: number
          versi: number
        }
        Insert: {
          berlaku_dari: string
          catatan?: string | null
          dibuat_oleh?: string | null
          dibuat_pada?: string
          id?: never
          produk_id: number
          versi: number
        }
        Update: {
          berlaku_dari?: string
          catatan?: string | null
          dibuat_oleh?: string | null
          dibuat_pada?: string
          id?: never
          produk_id?: number
          versi?: number
        }
        Relationships: [
          {
            foreignKeyName: "resep_versi_dibuat_oleh_fkey"
            columns: ["dibuat_oleh"]
            isOneToOne: false
            referencedRelation: "pengguna"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "resep_versi_produk_id_fkey"
            columns: ["produk_id"]
            isOneToOne: false
            referencedRelation: "produk"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "resep_versi_produk_id_fkey"
            columns: ["produk_id"]
            isOneToOne: false
            referencedRelation: "v_buku"
            referencedColumns: ["produk_id"]
          },
        ]
      }
      shift: {
        Row: {
          catatan: string | null
          dibuka_oleh: string
          dibuka_pada: string
          ditutup_oleh: string | null
          ditutup_pada: string | null
          id: number
          kas_awal: number
        }
        Insert: {
          catatan?: string | null
          dibuka_oleh: string
          dibuka_pada?: string
          ditutup_oleh?: string | null
          ditutup_pada?: string | null
          id?: never
          kas_awal?: number
        }
        Update: {
          catatan?: string | null
          dibuka_oleh?: string
          dibuka_pada?: string
          ditutup_oleh?: string | null
          ditutup_pada?: string | null
          id?: never
          kas_awal?: number
        }
        Relationships: [
          {
            foreignKeyName: "shift_dibuka_oleh_fkey"
            columns: ["dibuka_oleh"]
            isOneToOne: false
            referencedRelation: "pengguna"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "shift_ditutup_oleh_fkey"
            columns: ["ditutup_oleh"]
            isOneToOne: false
            referencedRelation: "pengguna"
            referencedColumns: ["id"]
          },
        ]
      }
      stok_gerakan: {
        Row: {
          bahan_id: number
          catatan: string | null
          client_request_id: string | null
          dicatat_oleh: string | null
          id: number
          jenis: string
          jumlah: number
          ref_id: number | null
          ref_tabel: string | null
          terjadi_pada: string
        }
        Insert: {
          bahan_id: number
          catatan?: string | null
          client_request_id?: string | null
          dicatat_oleh?: string | null
          id?: never
          jenis: string
          jumlah: number
          ref_id?: number | null
          ref_tabel?: string | null
          terjadi_pada?: string
        }
        Update: {
          bahan_id?: number
          catatan?: string | null
          client_request_id?: string | null
          dicatat_oleh?: string | null
          id?: never
          jenis?: string
          jumlah?: number
          ref_id?: number | null
          ref_tabel?: string | null
          terjadi_pada?: string
        }
        Relationships: [
          {
            foreignKeyName: "stok_gerakan_bahan_id_fkey"
            columns: ["bahan_id"]
            isOneToOne: false
            referencedRelation: "bahan"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "stok_gerakan_bahan_id_fkey"
            columns: ["bahan_id"]
            isOneToOne: false
            referencedRelation: "v_buku"
            referencedColumns: ["bahan_id"]
          },
          {
            foreignKeyName: "stok_gerakan_bahan_id_fkey"
            columns: ["bahan_id"]
            isOneToOne: false
            referencedRelation: "v_stok_bahan"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "stok_gerakan_bahan_id_fkey"
            columns: ["bahan_id"]
            isOneToOne: false
            referencedRelation: "v_stok_menipis"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "stok_gerakan_dicatat_oleh_fkey"
            columns: ["dicatat_oleh"]
            isOneToOne: false
            referencedRelation: "pengguna"
            referencedColumns: ["id"]
          },
        ]
      }
      transaksi: {
        Row: {
          alasan_batal: string | null
          catatan: string | null
          client_request_id: string | null
          dibatalkan_oleh: string | null
          dibatalkan_pada: string | null
          dicatat_oleh: string | null
          id: number
          nomor: string
          shift_id: number | null
          terjadi_pada: string
          total: number
          wadah_id: number
        }
        Insert: {
          alasan_batal?: string | null
          catatan?: string | null
          client_request_id?: string | null
          dibatalkan_oleh?: string | null
          dibatalkan_pada?: string | null
          dicatat_oleh?: string | null
          id?: never
          nomor: string
          shift_id?: number | null
          terjadi_pada?: string
          total: number
          wadah_id: number
        }
        Update: {
          alasan_batal?: string | null
          catatan?: string | null
          client_request_id?: string | null
          dibatalkan_oleh?: string | null
          dibatalkan_pada?: string | null
          dicatat_oleh?: string | null
          id?: never
          nomor?: string
          shift_id?: number | null
          terjadi_pada?: string
          total?: number
          wadah_id?: number
        }
        Relationships: [
          {
            foreignKeyName: "transaksi_dibatalkan_oleh_fkey"
            columns: ["dibatalkan_oleh"]
            isOneToOne: false
            referencedRelation: "pengguna"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "transaksi_dicatat_oleh_fkey"
            columns: ["dicatat_oleh"]
            isOneToOne: false
            referencedRelation: "pengguna"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "transaksi_shift_id_fkey"
            columns: ["shift_id"]
            isOneToOne: false
            referencedRelation: "shift"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "transaksi_wadah_id_fkey"
            columns: ["wadah_id"]
            isOneToOne: false
            referencedRelation: "kas_wadah"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "transaksi_wadah_id_fkey"
            columns: ["wadah_id"]
            isOneToOne: false
            referencedRelation: "v_saldo_kas"
            referencedColumns: ["id"]
          },
        ]
      }
      transaksi_item: {
        Row: {
          bahan_bean_id: number | null
          bean_snapshot: string | null
          harga_satuan: number
          hpp_satuan: number
          id: number
          laba: number | null
          nama_snapshot: string
          produk_id: number
          qty: number
          resep_versi_id: number | null
          total: number | null
          transaksi_id: number
        }
        Insert: {
          bahan_bean_id?: number | null
          bean_snapshot?: string | null
          harga_satuan: number
          hpp_satuan: number
          id?: never
          laba?: number | null
          nama_snapshot: string
          produk_id: number
          qty: number
          resep_versi_id?: number | null
          total?: number | null
          transaksi_id: number
        }
        Update: {
          bahan_bean_id?: number | null
          bean_snapshot?: string | null
          harga_satuan?: number
          hpp_satuan?: number
          id?: never
          laba?: number | null
          nama_snapshot?: string
          produk_id?: number
          qty?: number
          resep_versi_id?: number | null
          total?: number | null
          transaksi_id?: number
        }
        Relationships: [
          {
            foreignKeyName: "transaksi_item_bahan_bean_id_fkey"
            columns: ["bahan_bean_id"]
            isOneToOne: false
            referencedRelation: "bahan"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "transaksi_item_bahan_bean_id_fkey"
            columns: ["bahan_bean_id"]
            isOneToOne: false
            referencedRelation: "v_buku"
            referencedColumns: ["bahan_id"]
          },
          {
            foreignKeyName: "transaksi_item_bahan_bean_id_fkey"
            columns: ["bahan_bean_id"]
            isOneToOne: false
            referencedRelation: "v_stok_bahan"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "transaksi_item_bahan_bean_id_fkey"
            columns: ["bahan_bean_id"]
            isOneToOne: false
            referencedRelation: "v_stok_menipis"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "transaksi_item_produk_id_fkey"
            columns: ["produk_id"]
            isOneToOne: false
            referencedRelation: "produk"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "transaksi_item_produk_id_fkey"
            columns: ["produk_id"]
            isOneToOne: false
            referencedRelation: "v_buku"
            referencedColumns: ["produk_id"]
          },
          {
            foreignKeyName: "transaksi_item_resep_versi_id_fkey"
            columns: ["resep_versi_id"]
            isOneToOne: false
            referencedRelation: "resep_versi"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "transaksi_item_transaksi_id_fkey"
            columns: ["transaksi_id"]
            isOneToOne: false
            referencedRelation: "transaksi"
            referencedColumns: ["id"]
          },
        ]
      }
      tutup_kasir: {
        Row: {
          catatan: string | null
          ditutup_oleh: string | null
          ditutup_pada: string
          id: number
          saldo_fisik: number
          saldo_sistem: number
          selisih: number | null
          tanggal: string
          wadah_id: number
        }
        Insert: {
          catatan?: string | null
          ditutup_oleh?: string | null
          ditutup_pada?: string
          id?: never
          saldo_fisik: number
          saldo_sistem: number
          selisih?: number | null
          tanggal: string
          wadah_id: number
        }
        Update: {
          catatan?: string | null
          ditutup_oleh?: string | null
          ditutup_pada?: string
          id?: never
          saldo_fisik?: number
          saldo_sistem?: number
          selisih?: number | null
          tanggal?: string
          wadah_id?: number
        }
        Relationships: [
          {
            foreignKeyName: "tutup_kasir_ditutup_oleh_fkey"
            columns: ["ditutup_oleh"]
            isOneToOne: false
            referencedRelation: "pengguna"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "tutup_kasir_wadah_id_fkey"
            columns: ["wadah_id"]
            isOneToOne: false
            referencedRelation: "kas_wadah"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "tutup_kasir_wadah_id_fkey"
            columns: ["wadah_id"]
            isOneToOne: false
            referencedRelation: "v_saldo_kas"
            referencedColumns: ["id"]
          },
        ]
      }
    }
    Views: {
      v_buku: {
        Row: {
          aktif: boolean | null
          bahan_id: number | null
          harga_beli: number | null
          harga_jual: number | null
          isbn: string | null
          judul: string | null
          penulis: string | null
          produk_id: number | null
          stok: number | null
        }
        Relationships: []
      }
      v_harga_produk: {
        Row: {
          bahan_bean_id: number | null
          bean_nama: string | null
          harga_jual: number | null
          hpp: number | null
          produk_id: number | null
          produk_nama: string | null
        }
        Relationships: []
      }
      v_saldo_kas: {
        Row: {
          id: number | null
          jenis: string | null
          nama: string | null
          saldo: number | null
        }
        Relationships: []
      }
      v_stok_bahan: {
        Row: {
          id: number | null
          nama: string | null
          satuan: string | null
          stok: number | null
        }
        Relationships: []
      }
      v_stok_menipis: {
        Row: {
          ambang_stok: number | null
          id: number | null
          nama: string | null
          satuan: string | null
          stok: number | null
        }
        Relationships: []
      }
    }
    Functions: {
      batalkan_transaksi: {
        Args: { p_alasan: string; p_transaksi_id: number }
        Returns: undefined
      }
      buat_transaksi: {
        Args: {
          p_catatan?: string
          p_client_request_id?: string
          p_items: Json
          p_wadah_id: number
        }
        Returns: Json
      }
      buat_wadah_kas: {
        Args: { p_jenis: string; p_nama: string; p_saldo_awal: number }
        Returns: number
      }
      catat_kas: {
        Args: {
          p_catatan?: string
          p_jumlah: number
          p_kategori: string
          p_wadah_id: number
        }
        Returns: number
      }
      catat_keluar_stok: {
        Args: {
          p_bahan_id: number
          p_catatan?: string
          p_jenis: string
          p_jumlah: number
        }
        Returns: number
      }
      catat_opname: {
        Args: { p_bahan_id: number; p_catatan?: string; p_jumlah_fisik: number }
        Returns: number
      }
      atur_menu_bean: { Args: { p_baris: Json; p_produk_id: number }; Returns: number }
      catat_pembelian_bean: {
        Args: {
          p_gram: number
          p_harga_total: number
          p_nama: string
          p_proses: string
          p_roaster: string
          p_tgl_roast: string
          p_varian_id: number
          p_wadah_id: number
        }
        Returns: number
      }
      catat_pembelian_buku: {
        Args: {
          p_buku_id: number
          p_client_request_id: string
          p_harga_total: number
          p_jumlah: number
          p_wadah_id: number
        }
        Returns: number
      }
      catat_stok_awal_bean: {
        Args: {
          p_gram: number
          p_harga_per_gram: number
          p_nama: string
          p_proses: string
          p_roaster: string
          p_tgl_roast: string
          p_varian_id: number
        }
        Returns: number
      }
      catat_stok_awal_buku: { Args: { p_baris: Json }; Returns: number }
      harga_bahan: {
        Args: { p_bahan_id: number; p_tanggal?: string }
        Returns: number
      }
      hitung_harga_jual: {
        Args: { p_hpp: number; p_produk_id: number }
        Returns: number
      }
      hitung_hpp: {
        Args: {
          p_bahan_bean_id: number
          p_produk_id: number
          p_tanggal?: string
        }
        Returns: number
      }
      laporan_arus_kas: {
        Args: { p_dari: string; p_sampai: string }
        Returns: {
          kode: string
          nama: string
          tipe_akun: string
          total: number
        }[]
      }
      laporan_laba_rugi: {
        Args: { p_dari: string; p_sampai: string }
        Returns: {
          beban: number
          hpp_terjual: number
          laba_bersih: number
          laba_kotor: number
          pendapatan: number
          susut: number
        }[]
      }
      nilai_susut: {
        Args: { p_dari: string; p_sampai: string }
        Returns: number
      }
      nomor_transaksi: { Args: never; Returns: string }
      resep_aktif: {
        Args: { p_produk_id: number; p_tanggal?: string }
        Returns: number
      }
      saldo_kas: {
        Args: never
        Returns: {
          id: number
          jenis: string
          nama: string
          saldo: number
        }[]
      }
      simpan_bahan_non_bean: {
        Args: {
          p_bahan_id?: number
          p_berlaku_dari: string
          p_harga_total: number
          p_jumlah_kemasan: number
          p_nama: string
          p_satuan: string
        }
        Returns: number
      }
      simpan_varian_bean: {
        Args: { p_aktif: boolean; p_id: number; p_jenis: string; p_nama: string }
        Returns: number
      }
      simpan_buku: {
        Args: {
          p_aktif?: boolean
          p_buku_id?: number
          p_harga_beli: number
          p_harga_jual: number
          p_isbn: string
          p_judul: string
          p_penulis: string
        }
        Returns: number
      }
      simpan_resep_baru: {
        Args: { p_baris: Json; p_catatan?: string; p_produk_id: number }
        Returns: number
      }
      takaran_bean: {
        Args: { p_lot_id: number; p_produk_id: number }
        Returns: number
      }
      tes_buat_pengguna: {
        Args: { p_id: string; p_nama: string; p_peran: string }
        Returns: string
      }
      tes_jadi: { Args: { p_id: string }; Returns: undefined }
      tes_jadi_anon: { Args: never; Returns: undefined }
      transfer_kas: {
        Args: {
          p_catatan?: string
          p_dari: number
          p_jumlah: number
          p_ke: number
        }
        Returns: number
      }
      tutup_kasir_harian: {
        Args: { p_catatan?: string; p_saldo_fisik: number; p_wadah_id: number }
        Returns: number
      }
      ubah_lot_bean: {
        Args: {
          p_aktif: boolean
          p_harga_per_gram: number
          p_lot_id: number
          p_nama: string
          p_proses: string
          p_roaster: string
          p_tgl_roast: string
          p_varian_id: number
        }
        Returns: undefined
      }
      untung_per_lot: {
        Args: never
        Returns: {
          gelas: number
          hpp: number
          kelompok: string
          laba: number
          lot_id: number
          nama: string
          pendapatan: number
          susut_gram: number
        }[]
      }
    }
    Enums: {
      [_ in never]: never
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
}

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] &
        DefaultSchema["Views"])
    ? (DefaultSchema["Tables"] &
        DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R
      }
      ? R
      : never
    : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Insert: infer I
      }
      ? I
      : never
    : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Update: infer U
      }
      ? U
      : never
    : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends (DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never) = never,
> = DefaultSchemaEnumNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
    ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
    : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends (PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never) = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never

export const Constants = {
  graphql_public: {
    Enums: {},
  },
  public: {
    Enums: {},
  },
} as const

