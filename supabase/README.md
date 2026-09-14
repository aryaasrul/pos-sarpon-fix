# Database POS Toko Terang (schema baru)

Schema baru untuk perombakan POS. Menumpang project Supabase yang sama dengan
aplikasi lama; nama tabel tidak ada yang bertabrakan.

## Menjalankan lokal

```bash
sudo systemctl start docker
npx supabase@2.117.0 start
npx supabase@2.117.0 db reset      # terapkan seluruh migration
npx supabase@2.117.0 test db       # jalankan pgTAP
```

Mematikan stack: `npx supabase@2.117.0 stop --no-backup`

## Aturan yang tidak boleh dilanggar

1. **Tidak ada trigger** pada `transaksi`, `transaksi_item`, `stok_gerakan`,
   `kas_gerakan` selain penolak UPDATE/DELETE. Dijaga oleh `tests/14_tanpa_trigger.sql`.
   Aturan ini lahir dari bug produksi yang memotong stok dua kali.
2. **Ledger append-only.** Koreksi lewat baris baru, bukan UPDATE.
3. **Harga dan HPP hanya dihitung di SQL**, tidak diduplikasi ke TypeScript.
4. **Setiap view** memakai `with (security_invoker = true)`.
5. **Setiap function baru:** `revoke execute ... from public` lalu grant eksplisit.
6. **`revoke ... from public` tidak mencabut EXECUTE milik `anon`.** Di Supabase,
   `anon`, `authenticated`, dan `service_role` masing-masing diberi EXECUTE
   secara terpisah lewat `ALTER DEFAULT PRIVILEGES` — jadi `PUBLIC` bukan
   target yang tepat. Setiap function baru wajib juga `revoke execute ... from
   anon` secara eksplisit. Dijaga menyeluruh (seluruh katalog, bukan daftar
   nama) oleh `tests/13_hak_akses.sql`.
7. **Seluruh penulisan ledger lewat RPC `SECURITY DEFINER`.** `authenticated`
   sengaja hanya diberi `SELECT` pada `stok_gerakan`, `kas_gerakan`,
   `transaksi`, `transaksi_item`, dan `tutup_kasir`. RLS policy penulisan di
   tabel-tabel itu tetap didefinisikan tapi tidak pernah tercapai (unreachable)
   karena tidak ada grant tulis yang mendasarinya. Jangan mengembalikan grant
   tulis untuk "memperbaiki" policy mati itu tanpa mempertimbangkan ulang
   apakah penulisan langsung itu memang seharusnya ada.

## Membuat migration baru

```bash
npx supabase@2.117.0 migration new <nama_dalam_bahasa_indonesia>
```

Jangan mengarang nama file migration.
