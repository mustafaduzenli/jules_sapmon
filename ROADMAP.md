# SAP Hata İzleme Kokpiti (ZBC_MON) - Roadmap

## 1. Proje Özeti
SAP ERP, SAP PO ve SAP MII sistemlerinden hata ve olay verilerini merkezi bir S/4HANA sisteminde (Hub) toplayan, ALV tabanlı bir izleme kokpitidir. Sistem, hata konsolidasyonu, modül ataması, alert yönetimi ve problem-çözüm eşleşmesi sağlar.

## 2. Mimari ve Bileşenler

### Paket ve İsimlendirme
*   **Paket:** `ZBC_MON`
*   **Ön Ek:** `ZBC_MON_`
*   **Sınıflar:** `ZBC_MON_CLnn`
*   **Tablolar:** `ZBC_MON_T00`..`T99`

### Veri Modeli (MVP)

#### Konfigürasyon (T00-T09)
*   **ZBC_MON_T01 (Sistem Envanteri):** Bağlanılacak uzak sistemler (RFC, HTTP, DB).
*   **ZBC_MON_T03 (Toplayıcı Parametreleri):** Hangi sistemden ne kadar geriye dönük veri çekileceği.
*   **ZBC_MON_T06 (IDocType Modül Eşleme):** IDoc tipine göre modül (SD, MM, FI vs.) belirleme.

#### Operasyonel Veri (T10-T19)
*   **ZBC_MON_T10 (Olay Deposu):** Merkezi hata tablosu.
    *   *Key:* `ERR_GUID` (RAW16)
    *   *Detay:* `REF_ID`, `REF_CTX`, `SIG_HASH` (Deduplication için).

#### Alert Yönetimi (T20-T29)
*   **ZBC_MON_T20 (Eşikler):** Alert kuralları (örn: 5 dakikada 10 hata).
*   **ZBC_MON_T21 (Abonelik):** Kimin bilgilendirileceği (Mail/SAPMsg).
*   **ZBC_MON_T22 (Bildirim Logu):** Gönderilen bildirimler.

#### Problem Yönetimi (T30-T39)
*   **ZBC_MON_T30 (Problemler):** Tanımlı problem kayıtları.
*   **ZBC_MON_T31 (Çözümler):** Bilgi bankası (Knowledge Base).
*   **ZBC_MON_T32 (Prob-Çöz Eşleme):** Hangi probleme hangi çözüm uygulanır.

#### Kontroller (T40-T49)
*   **ZBC_MON_T40 (Check Tanım):** Aktif sistem kontrolleri (Ping, Tablo Sayımı).
*   **ZBC_MON_T41 (Check Run):** Kontrol sonuçları.

### Sınıflar ve İş Mantığı

*   **ZBC_MON_CL01 (Collector Factory):**
    *   Veri toplama mantığını yönetir.
    *   `ZBC_MON_T01`'den sistemleri okur.
    *   ERP (RFC), PO (HTTP), MII (DB Connection) adaptörlerini seçer.
    *   Veriyi `ZBC_MON_T10` tablosuna yazar (Upsert / Deduplication).
    *   Modül türetimi (`DERIVE_MODULE`) yapar.
*   **ZBC_MON_CL02 (Alert Engine):**
    *   `ZBC_MON_T10` ve `T41` verilerini analiz eder.
    *   `ZBC_MON_T20` kurallarına göre eşik kontrolü yapar.
    *   `ZBC_MON_T21` abonelerine bildirim gönderir ve `T22`'ye loglar.
*   **ZBC_MON_CL03 (Problem & Solution Engine):**
    *   Problem ve Çözüm veritabanı yönetimi (Gelecek kapsam).
*   **ZBC_MON_CL04 (Check Engine):**
    *   Sistem kontrollerinin (T40/T41) yürütülmesi (Gelecek kapsam).

### RFC Fonksiyonları
*   **ZBC_MON_FG01 / ZBC_MON_FM01 (Collector RFC):**
    *   Uzak sistemlerde (veya lokalde) `ZBC_MON_CL01` metodlarını çağırarak veri toplar.

### Programlar
*   **ZBC_MON_P01 (Engine):** Periyodik çalışan rapor. CL01 ve CL02'yi tetikler.
*   **ZBC_MON_P02 (Cockpit):** Kullanıcı arayüzü (ALV). Filtreleme, detay görüntüleme ve çözüm veritabanına erişim sağlar.

---

## 3. Akış Şeması (Call Flow)

1.  **ZBC_MON_P01** çalışır.
2.  **CL01->COLLECT_ALL()**:
    *   `SELECT * FROM ZBC_MON_T01 WHERE ACTIVE = 'X'.`
    *   Sistem tipine göre (ERP/PO/MII) ilgili adaptörü çağırır.
    *   Uzak sistemden ham veriyi çeker.
    *   `DERIVE_MODULE` ile modül bilgisini bulur (T06 tablosu veya heuristik).
    *   `SIG_HASH` hesaplar ve `ZBC_MON_T10` tablosuna yazar.
3.  **CL02->PROCESS_ALERTS()**:
    *   `ZBC_MON_T20` kurallarını okur.
    *   Belirlenen pencere (window) içinde T10'dan istatistik toplar.
    *   Eşik aşılırsa `ZBC_MON_T21`'deki alıcıları bulur.
    *   Mail atar ve `ZBC_MON_T22`'ye kaydeder.
4.  **Kullanıcı** `ZBC_MON_P02` çalıştırır:
    *   T10'daki verileri izler.
    *   Hatalara atanmış Çözüm (T31) varsa görüntüler.

---

## 4. MVP Kapsamı

*   **Desteklenen Kaynak:** Sadece SAP ERP (RFC üzerinden).
*   **Fonksiyon:** Veri toplama, T10'a yazma, Temel Alerting, ALV Görüntüleme.
*   **Eksik:** MII/PO adaptörleri, T02/T05/T07 tabloları (sonraki faz).
