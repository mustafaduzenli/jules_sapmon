CLASS zcl_mon_core DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC .

  PUBLIC SECTION.
    TYPES: tt_errors TYPE STANDARD TABLE OF zmon_error WITH DEFAULT KEY. " Assuming ZMON_ERROR structure exists

    METHODS write_error
      IMPORTING
        it_errors TYPE tt_errors.

    METHODS process_errors.

  PROTECTED SECTION.
  PRIVATE SECTION.
    METHODS create_problem
      IMPORTING
        iv_system_id TYPE char10
        iv_interface TYPE char30
        iv_count     TYPE int4.
ENDCLASS.



CLASS zcl_mon_core IMPLEMENTATION.

  METHOD write_error.
    " Bulk insert errors into Database
    " INSERT zmon_error FROM TABLE it_errors.
    " COMMIT WORK.
  ENDMETHOD.

  METHOD process_errors.
    " 1. Select unprocessed errors (Status = 'N')
    " SELECT * FROM zmon_error INTO TABLE @DATA(lt_new_errors) WHERE status = 'N'.

    " 2. Group by System/Interface
    " LOOP AT lt_new_errors INTO DATA(ls_error) GROUP BY ( system = ls_error-system_id interface = ls_error-interface ) INTO DATA(group).
    "    Check ZMON_CONFIG for this system/interface
    "    If count( group ) > threshold
    "       create_problem( ... ).
    " ENDLOOP.

    " 3. Update status to 'P' (Processed)
  ENDMETHOD.

  METHOD create_problem.
    " Insert into ZMON_PROBLEM
    DATA: ls_problem TYPE zmon_problem. " Assuming structure

    ls_problem-system_id = iv_system_id.
    ls_problem-status    = 'O'. " Open
    ls_problem-priority  = '1'.
    CONCATENATE 'High error count detected for' iv_interface INTO ls_problem-description SEPARATED BY space.

    " INSERT zmon_problem FROM ls_problem.
  ENDMETHOD.

ENDCLASS.
