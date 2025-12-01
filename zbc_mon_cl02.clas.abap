CLASS zbc_mon_cl02 DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC .

  PUBLIC SECTION.
    METHODS:
      process_alerts.

  PROTECTED SECTION.
  PRIVATE SECTION.
    METHODS:
      check_threshold
        IMPORTING is_thresh TYPE zbc_mon_t20,

      send_notification
        IMPORTING is_thresh TYPE zbc_mon_t20
                  iv_count  TYPE int4.
ENDCLASS.



CLASS zbc_mon_cl02 IMPLEMENTATION.

  METHOD process_alerts.
    DATA: lt_thresh TYPE TABLE OF zbc_mon_t20.

    " 1. Get Active Thresholds
    SELECT * FROM zbc_mon_t20 INTO TABLE lt_thresh WHERE active = 'X'.

    LOOP AT lt_thresh INTO DATA(ls_thresh).
      check_threshold( ls_thresh ).
    ENDLOOP.

  ENDMETHOD.

  METHOD check_threshold.
    DATA: lv_count TYPE int4.
    DATA: lv_start_ts TYPE timestamp.
    DATA: lv_now_ts TYPE timestamp.
    DATA: lv_now_tsl TYPE timestampl.
    DATA: lv_start_tsl TYPE timestampl.

    " Use TIMESTAMPL for calculation precision, then convert to TIMESTAMP
    GET TIME STAMP FIELD lv_now_tsl.

    " Calculate Window Start
    DATA: lv_seconds TYPE tzntstmpl.
    lv_seconds = is_thresh-window_min * 60 * -1.

    TRY.
        cl_abap_tstmp=>add(
          EXPORTING
            tstmp   = lv_now_tsl
            secs    = lv_seconds
          IMPORTING
            r_tstmp = lv_start_tsl ).
      CATCH cx_parameter_invalid_range cx_parameter_invalid_type.
        RETURN.
    ENDTRY.

    " Convert back to short timestamp for DB query (DEC 15)
    " Direct assignment works (truncates decimals)
    lv_start_ts = lv_start_tsl.

    " 2. Count Errors in Window
    SELECT COUNT(*) FROM zbc_mon_t10 INTO lv_count
      WHERE sys_id   = is_thresh-sys_id
        AND created_at >= lv_start_ts.

    " 3. Trigger Alert
    IF lv_count >= is_thresh-limit_val.
      send_notification( is_thresh = is_thresh iv_count = lv_count ).
    ENDIF.

  ENDMETHOD.

  METHOD send_notification.
    DATA: lt_subs TYPE TABLE OF zbc_mon_t21.
    DATA: ls_log  TYPE zbc_mon_t22.

    " 1. Get Subscribers
    SELECT * FROM zbc_mon_t21 INTO TABLE lt_subs
      WHERE thresh_id = is_thresh-thresh_id.

    LOOP AT lt_subs INTO DATA(ls_sub).
      " 2. Send (Mock)
      " IF ls_sub-target_type = 'MAIL'. ... ENDIF.
    ENDLOOP.

    " 3. Log Notification
    TRY.
        ls_log-notif_guid = cl_system_uuid=>create_uuid_x16_static( ).
        ls_log-thresh_id  = is_thresh-thresh_id.
        GET TIME STAMP FIELD ls_log-sent_at. " DEC 21 to DEC 15 auto-cast
        ls_log-status     = 'S'.
        INSERT zbc_mon_t22 FROM ls_log.
      CATCH cx_uuid_error.
    ENDTRY.

  ENDMETHOD.

ENDCLASS.
