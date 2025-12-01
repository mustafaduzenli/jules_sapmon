REPORT zbc_mon_engine.

*---------------------------------------------------------------------*
* SAP Error Monitoring Engine (Periodic Job)
* Package: ZBC_MON
*---------------------------------------------------------------------*

DATA: lo_collector TYPE REF TO zbc_mon_cl01,
      lo_alerter   TYPE REF TO zbc_mon_cl02.

START-OF-SELECTION.

  WRITE: / 'Starting ZBC_MON Engine...'.

  " 1. Run Collector
  CREATE OBJECT lo_collector.
  TRY.
      lo_collector->collect_all( ).
      WRITE: / 'Collection completed.'.
    CATCH cx_root INTO DATA(lx_root).
      WRITE: / 'Collection Error:', lx_root->get_text( ).
  ENDTRY.

  " 2. Run Alert Engine
  CREATE OBJECT lo_alerter.
  TRY.
      lo_alerter->process_alerts( ).
      WRITE: / 'Alert processing completed.'.
    CATCH cx_root INTO DATA(lx_root2).
      WRITE: / 'Alert Error:', lx_root2->get_text( ).
  ENDTRY.
