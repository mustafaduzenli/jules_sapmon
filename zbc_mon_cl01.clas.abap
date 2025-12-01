CLASS zbc_mon_cl01 DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC .

  PUBLIC SECTION.
    " Using Global Types instead of Local Types
    METHODS:
      collect_all,

      collect_local_data
        IMPORTING iv_since       TYPE timestamp
                  iv_max_rows    TYPE int4 DEFAULT 1000
                  iv_sys_id      TYPE sysid
        RETURNING VALUE(rt_data) TYPE zbc_mon_s01_tt1,

    " Helpers
    derive_module
      IMPORTING
        is_data          TYPE zbc_mon_s01
      RETURNING
        VALUE(rv_module) TYPE zbc_mon_e00.

  PROTECTED SECTION.
  PRIVATE SECTION.
    METHODS:
      process_system
        IMPORTING is_sys TYPE zbc_mon_t01,

      read_idocs
        IMPORTING iv_since       TYPE timestamp
                  iv_max_rows    TYPE int4
        RETURNING VALUE(rt_data) TYPE zbc_mon_s01_tt1,

      read_applogs
        IMPORTING iv_since       TYPE timestamp
                  iv_max_rows    TYPE int4
        RETURNING VALUE(rt_data) TYPE zbc_mon_s01_tt1,

      calculate_hash
        IMPORTING is_data        TYPE zbc_mon_s01
                  iv_sys_id      TYPE sysid
        RETURNING VALUE(rv_hash) TYPE char32,

      write_internal_error
        IMPORTING iv_sys_id   TYPE sysid
                  iv_src_type TYPE zbc_mon_e02
                  iv_message  TYPE char255.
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
    DATA: lt_raw_data TYPE zbc_mon_s01_tt1.
    DATA: lv_since    TYPE timestamp.
    DATA: lv_max_rows TYPE int4 VALUE 1000.
    DATA: ls_t03      TYPE zbc_mon_t03.
    DATA: lv_mins     TYPE int4.

    " Determine 'since' and 'max_rows' from ZBC_MON_T03
    " Logic: Get the most granular config for this system and source type (Priority)
    " Simplified: Check generic config for system
    SELECT SINGLE * FROM zbc_mon_t03 INTO ls_t03
      WHERE sys_id = is_sys-sys_id AND src_type = ''. " Default/Global setting

    IF sy-subrc = 0.
      lv_mins     = ls_t03-since_min.
      lv_max_rows = ls_t03-max_rows.
    ELSE.
      lv_mins = 60. " Default 1 hour
    ENDIF.

    DATA: lv_now TYPE timestamp.
    GET TIME STAMP FIELD lv_now.

    " Subtract minutes
    DATA: lv_secs TYPE tzntstmpl.
    lv_secs = lv_mins * 60 * -1.
    DATA: lv_now_l TYPE timestampl, lv_since_l TYPE timestampl.
    GET TIME STAMP FIELD lv_now_l.

    TRY.
      cl_abap_tstmp=>add( EXPORTING tstmp = lv_now_l secs = lv_secs RECEIVING r_tstmp = lv_since_l ).
      lv_since = lv_since_l.
    CATCH cx_root.
      lv_since = lv_now - 10000. " Fallback roughly
    ENDTRY.

    " 1. Collect Data based on System Type
    CASE is_sys-sys_type.
      WHEN 'ERP'.
        IF is_sys-rfc_dest = 'NONE'.
           lt_raw_data = collect_local_data( iv_since = lv_since iv_max_rows = lv_max_rows iv_sys_id = is_sys-sys_id ).
        ELSE.
           CALL FUNCTION 'ZBC_MON_FM01'
             DESTINATION is_sys-rfc_dest
             EXPORTING
               iv_since              = lv_since
               iv_max_rows           = lv_max_rows
               iv_sys_id             = is_sys-sys_id
             IMPORTING
               et_logs               = lt_raw_data
             EXCEPTIONS
               system_failure        = 1
               communication_failure = 2
               OTHERS                = 3.

           IF sy-subrc <> 0.
             " Handle RFC Error
             write_internal_error(
               iv_sys_id   = is_sys-sys_id
               iv_src_type = 'RFC'
               iv_message  = |RFC Failure: { sy-msgv1 } { sy-msgv2 }|
             ).
             RETURN.
           ENDIF.
        ENDIF.

      WHEN 'PO'.
        " lt_raw_data = collect_po_http( is_sys ). " TODO
      WHEN 'MII'.
        " lt_raw_data = collect_mii_db( is_sys ). " TODO
    ENDCASE.

    " 2. Persist Data (Upsert / Dedupe)
    LOOP AT lt_raw_data INTO DATA(ls_raw).
      DATA: ls_t10 TYPE zbc_mon_t10.
      DATA: lv_guid TYPE sysuuid_x16.

      " Calculate Hash for Deduplication
      DATA(lv_sign_hash) = calculate_hash( is_data = ls_raw iv_sys_id = is_sys-sys_id ).

      " Check if exists
      SELECT SINGLE err_guid FROM zbc_mon_t10 INTO lv_guid
        WHERE sign_hash = lv_sign_hash.

      IF sy-subrc <> 0.
        " Insert New
        TRY.
            ls_t10-err_guid   = cl_system_uuid=>create_uuid_x16_static( ).
          CATCH cx_uuid_error.
            CONTINUE.
        ENDTRY.
        ls_t10-sys_id     = is_sys-sys_id.
        ls_t10-src_type   = ls_raw-src_type.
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
        ls_t10-sign_hash  = lv_sign_hash.
        ls_t10-repetitions = 1.
        ls_t10-tcode      = ls_raw-tcode.
        GET TIME STAMP FIELD ls_t10-created_at.

        " Module Derivation
        ls_t10-modul = derive_module( ls_raw ).

        INSERT zbc_mon_t10 FROM ls_t10.
      ELSE.
        " Update Existing
        UPDATE zbc_mon_t10
          SET repetitions = repetitions + 1,
              changed_at  = ls_raw-timestmp " Use latest timestamp
          WHERE err_guid = lv_guid.
      ENDIF.
    ENDLOOP.

  ENDMETHOD.

  METHOD collect_local_data.
    " This method is called by the RFC ZBC_MON_FM01 (or locally)

    DATA: ls_t01 TYPE zbc_mon_t01.

    " Read Local Config for this specific system
    SELECT SINGLE * FROM zbc_mon_t01 INTO ls_t01
      WHERE sys_id = iv_sys_id AND active = 'X'.

    IF sy-subrc <> 0.
      RETURN. " No active configuration found for this system ID
    ENDIF.

    " IDocs
    IF ls_t01-src_idoc = 'X'.
        APPEND LINES OF read_idocs( iv_since = iv_since iv_max_rows = iv_max_rows ) TO rt_data.
    ENDIF.

    " AppLogs
    IF ls_t01-src_aplg = 'X'.
        APPEND LINES OF read_applogs( iv_since = iv_since iv_max_rows = iv_max_rows ) TO rt_data.
    ENDIF.

  ENDMETHOD.

  METHOD read_idocs.
    " Read EDIDC/EDIDS
    DATA: ls_data TYPE zbc_mon_s01.

    " Dynamic Select to avoid syntax errors if EDIDC doesn't exist (e.g. non-SAP system... wait, this IS ABAP)
    " We assume EDIDC exists.
    TYPES: BEGIN OF ty_edidc,
             docnum TYPE char16,
             status TYPE char02,
             mestyp TYPE char30,
             idoctp TYPE char30,
             cimtyp TYPE char30,
             upddat TYPE dats,
             updtim TYPE tims,
           END OF ty_edidc.
    DATA: lt_edidc TYPE TABLE OF ty_edidc.

    " Convert Timestamp to Date/Time for selection
    DATA: lv_date TYPE dats, lv_time TYPE tims.
    CONVERT TIME STAMP iv_since TIME ZONE sy-zonlo INTO DATE lv_date TIME lv_time.

    " Limit rows
    SELECT docnum status mestyp idoctp cimtyp upddat updtim
      FROM edidc
      INTO CORRESPONDING FIELDS OF TABLE lt_edidc
      UP TO iv_max_rows ROWS
      WHERE status = '51' " Error
        AND ( upddat > lv_date OR ( upddat = lv_date AND updtim >= lv_time ) ).

    LOOP AT lt_edidc INTO DATA(ls_doc).
       CLEAR ls_data.
       ls_data-src_type = 'IDOC'.
       ls_data-ref_id   = ls_doc-docnum.
       ls_data-ref_ctx  = |MESTYP={ ls_doc-mestyp };IDOCTP={ ls_doc-idoctp };CIMTYP={ ls_doc-cimtyp }|.
       ls_data-mestyp   = ls_doc-mestyp.
       ls_data-idoctp   = ls_doc-idoctp.
       ls_data-cimtyp   = ls_doc-cimtyp.
       CONVERT DATE ls_doc-upddat TIME ls_doc-updtim INTO TIME STAMP ls_data-timestmp TIME ZONE sy-zonlo.

       " Fetch Message (Simplified: just referencing IDoc)
       ls_data-message = |IDoc { ls_doc-docnum } failed|.
       ls_data-msgty   = 'E'.

       APPEND ls_data TO rt_data.
    ENDLOOP.

  ENDMETHOD.

  METHOD read_applogs.
    " Read BALHDR (Simplified)
    DATA: ls_data TYPE zbc_mon_s01.

    TYPES: BEGIN OF ty_balhdr,
             log_handle TYPE char22,
             object     TYPE char20,
             subobject  TYPE char20,
             aldate     TYPE dats,
             altime     TYPE tims,
           END OF ty_balhdr.
    DATA: lt_balhdr TYPE TABLE OF ty_balhdr.

    DATA: lv_date TYPE dats, lv_time TYPE tims.
    CONVERT TIME STAMP iv_since TIME ZONE sy-zonlo INTO DATE lv_date TIME lv_time.

    SELECT lognumber as log_handle object subobject aldate altime
      FROM balhdr
      INTO CORRESPONDING FIELDS OF TABLE lt_balhdr
      UP TO iv_max_rows ROWS
      WHERE msg_cnt_e > 0 " Has errors
        AND ( aldate > lv_date OR ( aldate = lv_date AND altime >= lv_time ) ).

    LOOP AT lt_balhdr INTO DATA(ls_log).
       CLEAR ls_data.
       ls_data-src_type = 'APLG'.
       ls_data-ref_id   = ls_log-log_handle.
       ls_data-ref_ctx  = |OBJ={ ls_log-object };SUB={ ls_log-subobject }|.
       CONVERT DATE ls_log-aldate TIME ls_log-altime INTO TIME STAMP ls_data-timestmp TIME ZONE sy-zonlo.
       ls_data-message  = 'Application Log Error'.
       ls_data-msgty    = 'E'.
       APPEND ls_data TO rt_data.
    ENDLOOP.

  ENDMETHOD.

  METHOD derive_module.
    " 1. Lookup T06 (IDoc Type -> Module)
    SELECT SINGLE modul FROM zbc_mon_t06 INTO rv_module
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
      rv_module = 'UNK'.
    ENDIF.

  ENDMETHOD.

  METHOD calculate_hash.
    DATA: lv_string TYPE string.

    CONCATENATE iv_sys_id is_data-src_type is_data-ref_id is_data-msgid is_data-msgno INTO lv_string.

    " Simple hash simulation
    rv_hash = lv_string.
  ENDMETHOD.

  METHOD write_internal_error.
    DATA: ls_t10 TYPE zbc_mon_t10.

    TRY.
        ls_t10-err_guid = cl_system_uuid=>create_uuid_x16_static( ).
      CATCH cx_uuid_error.
        RETURN.
    ENDTRY.

    ls_t10-sys_id   = iv_sys_id.
    ls_t10-src_type = iv_src_type.
    ls_t10-message  = iv_message.
    ls_t10-status   = 'N'.
    GET TIME STAMP FIELD ls_t10-created_at.
    ls_t10-repetitions = 1.

    " Hash for internal errors (avoid infinite duplication)
    CONCATENATE iv_sys_id iv_src_type iv_message INTO DATA(lv_str).
    ls_t10-sign_hash = lv_str.

    " Upsert Logic for Internal Error
    SELECT SINGLE err_guid FROM zbc_mon_t10 INTO @DATA(lv_guid) WHERE sign_hash = @ls_t10-sign_hash.
    IF sy-subrc = 0.
       UPDATE zbc_mon_t10 SET repetitions = repetitions + 1, changed_at = @ls_t10-created_at WHERE err_guid = @lv_guid.
    ELSE.
       INSERT zbc_mon_t10 FROM ls_t10.
    ENDIF.

  ENDMETHOD.

ENDCLASS.
