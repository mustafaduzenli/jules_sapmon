CLASS zcl_mon_dal_system DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC .

  PUBLIC SECTION.
    TYPES: BEGIN OF ty_remote_log,
             log_date   TYPE dats,
             log_time   TYPE tims,
             interface  TYPE char30,
             msg_text   TYPE char255,
             msg_class  TYPE char20,
             msg_number TYPE numc3,
           END OF ty_remote_log.
    TYPES: tt_remote_log TYPE STANDARD TABLE OF ty_remote_log WITH DEFAULT KEY.

    METHODS fetch_remote_logs
      IMPORTING
        iv_system_id   TYPE char10
      RETURNING
        VALUE(rt_logs) TYPE tt_remote_log
      RAISING
        cx_static_check . " Generic Exception for demo

  PROTECTED SECTION.
  PRIVATE SECTION.
    METHODS get_rfc_destination
      IMPORTING iv_system_id   TYPE char10
      RETURNING VALUE(rv_dest) TYPE char32.
ENDCLASS.



CLASS zcl_mon_dal_system IMPLEMENTATION.

  METHOD fetch_remote_logs.
    DATA: lv_rfc_dest TYPE char32.
    DATA: lt_logs     TYPE tt_remote_log.

    " 1. Get RFC Destination from Config (Mocked here, normally reads ZMON_CONFIG)
    lv_rfc_dest = get_rfc_destination( iv_system_id ).

    " 2. Call Remote RFC
    " CALL FUNCTION 'Z_REMOTE_READ_LOGS' DESTINATION lv_rfc_dest
    "   IMPORTING
    "     et_logs = lt_logs
    "   EXCEPTIONS
    "     system_failure        = 1
    "     communication_failure = 2.

    " Mocking return data for demonstration
    APPEND INITIAL LINE TO rt_logs ASSIGNING FIELD-SYMBOL(<ls_log>).
    <ls_log>-log_date = sy-datum.
    <ls_log>-log_time = sy-uzeit.
    <ls_log>-interface = 'ORDER_CREATE'.
    <ls_log>-msg_text  = 'Connection timed out'.

  ENDMETHOD.

  METHOD get_rfc_destination.
    " Logic to read ZMON_CONFIG
    CASE iv_system_id.
      WHEN 'ECC'. rv_dest = 'ECC_RFC_DEST'.
      WHEN 'PO'.  rv_dest = 'PO_RFC_DEST'.
      WHEN OTHERS. rv_dest = 'NONE'.
    ENDCASE.
  ENDMETHOD.

ENDCLASS.
