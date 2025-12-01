CLASS zbc_mon_cl01 DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC .

  PUBLIC SECTION.
    TYPES: BEGIN OF ty_log_data,
             ref_id   TYPE char30,
             ref_ctx  TYPE char120,
             timestmp TYPE timestampl,
             msgty    TYPE msgty,
             msgid    TYPE arbgb,
             msgno    TYPE msgnr,
             msgv1    TYPE msgv1,
             msgv2    TYPE msgv2,
             msgv3    TYPE msgv3,
             msgv4    TYPE msgv4,
             message  TYPE char255,
             mestyp   TYPE char30, " For Module Derivation
             idoctyp  TYPE char30, " For Module Derivation
           END OF ty_log_data.
    TYPES: tt_log_data TYPE STANDARD TABLE OF ty_log_data WITH DEFAULT KEY.

    METHODS:
      collect_all,

    " Helpers
    derive_module
      IMPORTING
        is_data          TYPE ty_log_data
      RETURNING
        VALUE(rv_module) TYPE zbc_mon_e03.

  PROTECTED SECTION.
  PRIVATE SECTION.
    METHODS:
      process_system
        IMPORTING is_sys TYPE zbc_mon_t01,

      collect_erp_rfc
        IMPORTING is_sys TYPE zbc_mon_t01
        RETURNING VALUE(rt_data) TYPE tt_log_data,

      calculate_hash
        IMPORTING is_data        TYPE ty_log_data
                  iv_sys_id      TYPE char10
                  iv_src_type    TYPE char10
        RETURNING VALUE(rv_hash) TYPE char32.
ENDCLASS.



CLASS zbc_mon_cl01 IMPLEMENTATION.

  METHOD collect_all.
    DATA: lt_systems TYPE TABLE OF zbc_mon_t01.

    SELECT * FROM zbc_mon_t01 INTO TABLE lt_systems WHERE active = 'X'.

    LOOP AT lt_systems INTO DATA(ls_sys).
      process_system( ls_sys ).
    ENDLOOP.

  ENDMETHOD.

  METHOD process_system.
    DATA: lt_raw_data TYPE tt_log_data.

    " 1. Collect Data based on System Type
    CASE is_sys-sys_type.
      WHEN 'ERP'.
        lt_raw_data = collect_erp_rfc( is_sys ).
      WHEN 'PO'.
        " lt_raw_data = collect_po_http( is_sys ). " TODO
      WHEN 'MII'.
        " lt_raw_data = collect_mii_db( is_sys ). " TODO
    ENDCASE.

    " 2. Persist Data (Upsert / Dedupe)
    LOOP AT lt_raw_data INTO DATA(ls_raw).
      DATA: ls_t10 TYPE zbc_mon_t10.

      " Calculate Hash for Deduplication
      ls_t10-sig_hash = calculate_hash( is_data = ls_raw iv_sys_id = is_sys-sys_id iv_src_type = 'IDOC' ). " Fixed to IDOC for MVP

      " Check if exists
      SELECT SINGLE err_guid FROM zbc_mon_t10 INTO @DATA(lv_guid)
        WHERE sig_hash = @ls_t10-sig_hash.

      IF sy-subrc <> 0.
        " Insert New
        TRY.
            ls_t10-err_guid   = cl_system_uuid=>create_uuid_x16_static( ).
          CATCH cx_uuid_error.
            CONTINUE.
        ENDTRY.
        ls_t10-sys_id     = is_sys-sys_id.
        ls_t10-src_type   = 'IDOC'. " Fixed for MVP
        ls_t10-ref_id     = ls_raw-ref_id.
        ls_t10-ref_ctx    = ls_raw-ref_ctx.
        ls_t10-timestmp   = ls_raw-timestmp.
        ls_t10-msgty      = ls_raw-msgty.
        ls_t10-msgid      = ls_raw-msgid.
        ls_t10-msgno      = ls_raw-msgno.
        ls_t10-msgv1      = ls_raw-msgv1.
        ls_t10-msgv2      = ls_raw-msgv2.
        ls_t10-msgv3      = ls_raw-msgv3.
        ls_t10-msgv4      = ls_raw-msgv4.
        ls_t10-message    = ls_raw-message.
        ls_t10-status     = 'N'.
        GET TIME STAMP FIELD ls_t10-created_at.

        " Module Derivation
        ls_t10-module = derive_module( ls_raw ).

        INSERT zbc_mon_t10 FROM ls_t10.
      ELSE.
        " Already exists - skip or update timestamp?
        " For MVP, we skip if hash matches.
      ENDIF.
    ENDLOOP.

  ENDMETHOD.

  METHOD collect_erp_rfc.
    " Implementation for RFC Call
    " The remote Function Module 'Z_REMOTE_READ_IDOC_ERRORS' must be available on the target system.
    " Expected signature:
    " EXPORTING: IV_SINCE (TIMESTAMPL)
    " IMPORTING: ET_LOGS (Table of ty_log_data format)

    DATA: ls_data TYPE ty_log_data.

    " Real Call Template:
    " CALL FUNCTION 'Z_REMOTE_READ_IDOC_ERRORS'
    "   DESTINATION is_sys-rfc_dest
    "   IMPORTING
    "     et_logs               = rt_data
    "   EXCEPTIONS
    "     system_failure        = 1
    "     communication_failure = 2
    "     OTHERS                = 3.
    " IF sy-subrc <> 0.
    "   RETURN. " Log error
    " ENDIF.

    " Mock Data 1 (Simulated for testing if RFC not available)
    ls_data-ref_id   = '0000001001'.
    ls_data-ref_ctx  = 'MESTYP=ORDERS;IDOCTYP=ORDERS05'.
    GET TIME STAMP FIELD ls_data-timestmp.
    ls_data-msgty    = 'E'.
    ls_data-msgid    = 'V1'.
    ls_data-msgno    = '001'.
    ls_data-message  = 'Customer blocked'.
    ls_data-mestyp   = 'ORDERS'.
    APPEND ls_data TO rt_data.

    " Mock Data 2
    ls_data-ref_id   = '0000001002'.
    ls_data-ref_ctx  = 'MESTYP=INVOIC;IDOCTYP=INVOIC02'.
    GET TIME STAMP FIELD ls_data-timestmp.
    ls_data-msgty    = 'E'.
    ls_data-msgid    = 'VF'.
    ls_data-msgno    = '044'.
    ls_data-message  = 'Account assignment error'.
    ls_data-mestyp   = 'INVOIC'.
    APPEND ls_data TO rt_data.

  ENDMETHOD.

  METHOD derive_module.
    " 1. Lookup T06 (IDoc Type -> Module)
    SELECT SINGLE module FROM zbc_mon_t06 INTO rv_module
      WHERE mestyp = is_data-mestyp.

    IF sy-subrc = 0.
      RETURN.
    ENDIF.

    " 2. Heuristics (Fallback)
    IF is_data-mestyp CP '*ORD*'.
      rv_module = 'SD'.
    ELSEIF is_data-mestyp CP '*INV*'.
      rv_module = 'FI'.
    ELSE.
      rv_module = 'UNKNOWN'.
    ENDIF.

  ENDMETHOD.

  METHOD calculate_hash.
    DATA: lv_string TYPE string.

    CONCATENATE iv_sys_id iv_src_type is_data-ref_id is_data-msgid is_data-msgno INTO lv_string.

    " Simple hash simulation (Production should use MD5/SHA)
    " rv_hash = cl_abap_message_digest=>calculate_hash_for_char( lv_string ).
    rv_hash = lv_string. " Simplified for now
  ENDMETHOD.

ENDCLASS.
