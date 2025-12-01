REPORT zmon_monitor_engine.

*---------------------------------------------------------------------*
* Monitor Engine - Periodic Job
*---------------------------------------------------------------------*

DATA: lo_dal  TYPE REF TO zcl_mon_dal_system,
      lo_core TYPE REF TO zcl_mon_core.

DATA: lt_logs TYPE zcl_mon_dal_system=>tt_remote_log,
      lt_db_errors TYPE STANDARD TABLE OF zmon_error. " Pseudo-type

START-OF-SELECTION.

  CREATE OBJECT lo_dal.
  CREATE OBJECT lo_core.

  " 1. Get List of Systems to Monitor (Mock)
  DATA: lt_systems TYPE TABLE OF char10.
  APPEND 'ECC' TO lt_systems.
  APPEND 'PO'  TO lt_systems.

  LOOP AT lt_systems INTO DATA(lv_system).

    " 2. Fetch Data
    TRY.
        CLEAR lt_logs.
        lt_logs = lo_dal->fetch_remote_logs( iv_system_id = lv_system ).

        IF lt_logs IS NOT INITIAL.
          " Map to DB format (Simplified)
          LOOP AT lt_logs INTO DATA(ls_log).
             DATA(ls_db_error) = VALUE zmon_error(
                system_id = lv_system
                msg_text  = ls_log-msg_text
                status    = 'N'
             ).
             APPEND ls_db_error TO lt_db_errors.
          ENDLOOP.

          " 3. Write to DB
          lo_core->write_error( lt_db_errors ).
        ENDIF.

      CATCH cx_root INTO DATA(lx_root).
        WRITE: / 'Error fetching from', lv_system, lx_root->get_text( ).
    ENDTRY.

  ENDLOOP.

  " 4. Process Rules & Create Problems
  lo_core->process_errors( ).

  WRITE: / 'Monitor Engine Run Completed'.
