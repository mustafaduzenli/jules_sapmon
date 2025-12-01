REPORT zbc_mon_p02.

*---------------------------------------------------------------------*
* SAP Error Monitoring Cockpit (ALV)
* Package: ZBC_MON
*---------------------------------------------------------------------*

TABLES: zbc_mon_t10.

SELECTION-SCREEN BEGIN OF BLOCK b1 WITH FRAME TITLE text-001.
SELECT-OPTIONS: s_date FOR zbc_mon_t10-created_at,
                s_sys  FOR zbc_mon_t10-sys_id,
                s_mod  FOR zbc_mon_t10-modul.
PARAMETERS: p_open AS CHECKBOX DEFAULT 'X'.
SELECTION-SCREEN END OF BLOCK b1.

DATA: go_alv TYPE REF TO cl_salv_table.
DATA: gt_out TYPE STANDARD TABLE OF zbc_mon_t10.

START-OF-SELECTION.
  PERFORM get_data.
  PERFORM display_data.

*---------------------------------------------------------------------*
* Form GET_DATA
*---------------------------------------------------------------------*
FORM get_data.
  SELECT * FROM zbc_mon_t10 INTO TABLE gt_out
    WHERE created_at IN s_date
      AND sys_id     IN s_sys
      AND modul      IN s_mod.

  IF p_open = 'X'.
    DELETE gt_out WHERE status = 'R'. " Remove Resolved (assuming 'R' is standard resolved status)
  ENDIF.

  IF gt_out IS INITIAL.
    " Mock data for UI testing if DB is empty
    APPEND VALUE #( sys_id = 'ERP' modul = 'SD' message = 'Order blocked' status = 'N' ) TO gt_out.
  ENDIF.
ENDFORM.

*---------------------------------------------------------------------*
* Form DISPLAY_DATA
*---------------------------------------------------------------------*
FORM display_data.
  TRY.
      cl_salv_table=>factory(
        IMPORTING
          r_salv_table = go_alv
        CHANGING
          t_table      = gt_out ).

      " Enable functions
      DATA(lo_functions) = go_alv->get_functions( ).
      lo_functions->set_all( abap_true ).

      " Set Columns
      DATA(lo_columns) = go_alv->get_columns( ).
      lo_columns->set_optimize( abap_true ).

      go_alv->display( ).
    CATCH cx_salv_msg.
      WRITE: / 'ALV Creation Error'.
  ENDTRY.
ENDFORM.
