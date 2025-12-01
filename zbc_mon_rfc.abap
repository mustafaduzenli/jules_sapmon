FUNCTION-POOL zbc_mon_fg01. " Collector Function RFC

*----------------------------------------------------------------------*
* FUNCTION ZBC_MON_FM01
*----------------------------------------------------------------------*
* Collector Function RFC
* Called by Central Hub to collect errors from this system
*----------------------------------------------------------------------*
* IMPORTING
*   VALUE(IV_SINCE) TYPE TIMESTAMP
*   VALUE(IV_MAX_ROWS) TYPE INT4 DEFAULT 1000
*   VALUE(IV_SYS_ID) TYPE SYSID
* EXPORTING
*   VALUE(ET_LOGS) TYPE ZBC_MON_S01_TT1
*----------------------------------------------------------------------*

FUNCTION zbc_mon_fm01.
*"----------------------------------------------------------------------
*"*"Local Interface:
*"  IMPORTING
*"     VALUE(IV_SINCE) TYPE  TIMESTAMP
*"     VALUE(IV_MAX_ROWS) TYPE  INT4 DEFAULT 1000
*"     VALUE(IV_SYS_ID) TYPE  SYSID
*"  EXPORTING
*"     VALUE(ET_LOGS) TYPE  ZBC_MON_S01_TT1
*"----------------------------------------------------------------------

  DATA: lo_collector TYPE REF TO zbc_mon_cl01.

  CREATE OBJECT lo_collector.

  " Call local collection logic
  " The collector class reads local ZBC_MON_T01 to determine what to collect
  et_logs = lo_collector->collect_local_data( iv_since = iv_since iv_max_rows = iv_max_rows iv_sys_id = iv_sys_id ).

ENDFUNCTION.
