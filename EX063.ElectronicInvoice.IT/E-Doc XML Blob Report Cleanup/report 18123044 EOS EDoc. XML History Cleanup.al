report 18123044 "EOS EDoc. XML History Cleanup"
{
    Caption = 'Electronic Document XML History Cleanup';
    Permissions = TableData "Sales Invoice Header" = rm,
                  TableData "Sales Cr.Memo Header" = rm,
                  TableData "Service Invoice Header" = rm,
                  TableData "Service Cr.Memo Header" = rm;
    ProcessingOnly = true;
    Extensible = false;

    requestpage
    {
        AboutTitle = 'Delete Stored FTE XML Files';
        AboutText = 'Permanently removes the stored XML files from posted sales invoices, sales credit memos, service invoices, and service credit memos posted on or before the selected date. The date must be no later than the first day of the month two months before the current month. The posted documents are retained.';

        layout
        {
            area(content)
            {
                group(Options)
                {
                    Caption = 'Options';
                    field(DeleteThroughDateCtrl; DeleteThroughDate)
                    {
                        ApplicationArea = All;
                        Caption = 'Delete XMLs with Posting Date up to';
                        NotBlank = true;
                        ShowMandatory = true;
                        ToolTip = 'Specifies the latest posting date of documents whose XML BLOBs will be deleted.';

                        trigger OnValidate()
                        begin
                            ValidateDeleteThroughDate();
                        end;
                    }
                }
            }
        }
    }

    trigger OnPreReport()
    begin
        ValidateDeleteThroughDate();

        if GuiAllowed() then begin
            SetDocumentCounts();
            ProgressDialog.Open(CountingProgressTxt);
            UpdateCountProgress(1, 2, 0, SalesInvoiceProgress[ProgressField::RowsToScan]);
            UpdateCountProgress(3, 4, 0, SalesCrMemoProgress[ProgressField::RowsToScan]);
            UpdateCountProgress(5, 6, 0, ServiceInvoiceProgress[ProgressField::RowsToScan]);
            UpdateCountProgress(7, 8, 0, ServiceCrMemoProgress[ProgressField::RowsToScan]);

            CountSalesInvoiceXml();
            CountSalesCrMemoXml();
            CountServiceInvoiceXml();
            CountServiceCrMemoXml();

            ProgressDialog.Close();
            ProgressDialog.Open(CleanupProgressTxt);
            UpdateCleanupProgress(1, 2, SalesInvoiceProgress[ProgressField::XmlRemaining], SalesInvoiceProgress[ProgressField::XmlTotal]);
            UpdateCleanupProgress(3, 4, SalesCrMemoProgress[ProgressField::XmlRemaining], SalesCrMemoProgress[ProgressField::XmlTotal]);
            UpdateCleanupProgress(5, 6, ServiceInvoiceProgress[ProgressField::XmlRemaining], ServiceInvoiceProgress[ProgressField::XmlTotal]);
            UpdateCleanupProgress(7, 8, ServiceCrMemoProgress[ProgressField::XmlRemaining], ServiceCrMemoProgress[ProgressField::XmlTotal]);
        end;

        CleanSalesInvoiceXml();
        CleanSalesCrMemoXml();
        CleanServiceInvoiceXml();
        CleanServiceCrMemoXml();

        if GuiAllowed() then
            ProgressDialog.Close();
    end;

    trigger OnPostReport()
    var
        TotalDeletedXmlCount: Integer;
    begin
        if not GuiAllowed() then
            exit;

        TotalDeletedXmlCount :=
            SalesInvoiceProgress[ProgressField::XmlDeleted] +
            SalesCrMemoProgress[ProgressField::XmlDeleted] +
            ServiceInvoiceProgress[ProgressField::XmlDeleted] +
            ServiceCrMemoProgress[ProgressField::XmlDeleted];

        Message(
            CleanupSummaryMsg,
            DeleteThroughDate,
            SalesInvoiceProgress[ProgressField::XmlDeleted],
            SalesCrMemoProgress[ProgressField::XmlDeleted],
            ServiceInvoiceProgress[ProgressField::XmlDeleted],
            ServiceCrMemoProgress[ProgressField::XmlDeleted],
            TotalDeletedXmlCount);
    end;

    var
        DeleteThroughDate: Date;
        ProgressDialog: Dialog;
        ProgressField: Option " ",RowsToScan,RowsScanned,XmlTotal,XmlRemaining,XmlDeleted;
        SalesInvoiceProgress: array[5] of Integer;
        SalesCrMemoProgress: array[5] of Integer;
        ServiceInvoiceProgress: array[5] of Integer;
        ServiceCrMemoProgress: array[5] of Integer;
        CountingProgressTxt: Label 'Counting XML BLOBs...\Sales Invoice Header: #1######## rows scanned @2@@@@@@@@@@@@\Sales Cr.Memo Header: #3######## rows scanned @4@@@@@@@@@@@@\Service Invoice Header: #5######## rows scanned @6@@@@@@@@@@@@\Service Cr.Memo Header: #7######## rows scanned @8@@@@@@@@@@@@';
        CleanupProgressTxt: Label 'Deleting XML BLOBs...\Sales Invoice Header: #1######## documents remaining @2@@@@@@@@@@@@\Sales Cr.Memo Header: #3######## documents remaining @4@@@@@@@@@@@@\Service Invoice Header: #5######## documents remaining @6@@@@@@@@@@@@\Service Cr.Memo Header: #7######## documents remaining @8@@@@@@@@@@@@';
        DeleteDateRequiredErr: Label 'A deletion date is required.';
        DeleteDateTooLateErr: Label 'The deletion date cannot be later than %1.', Comment = '%1 = latest allowed posting date';
        CleanupSummaryMsg: Label 'XML cleanup completed through %1.\Sales invoices: %2\Sales credit memos: %3\Service invoices: %4\Service credit memos: %5\Total XML files removed: %6', Comment = '%1 = posting date limit; %2 = sales invoice XML files deleted; %3 = sales credit memo XML files deleted; %4 = service invoice XML files deleted; %5 = service credit memo XML files deleted; %6 = total XML files deleted';

    local procedure ValidateDeleteThroughDate()
    var
        MaxAllowedDate: Date;
    begin
        if DeleteThroughDate = 0D then
            Error(DeleteDateRequiredErr);

        MaxAllowedDate := GetMaxAllowedDeleteDate();
        if DeleteThroughDate > MaxAllowedDate then
            Error(DeleteDateTooLateErr, Format(MaxAllowedDate));
    end;

    procedure SetDeleteThroughDate(NewDeleteThroughDate: Date)
    begin
        DeleteThroughDate := NewDeleteThroughDate;
    end;

    local procedure GetMaxAllowedDeleteDate(): Date
    var
        CurrentDate: Date;
        CurrentMonthStart: Date;
    begin
        CurrentDate := Today();
        CurrentMonthStart := DMY2Date(1, Date2DMY(CurrentDate, 2), Date2DMY(CurrentDate, 3));
        exit(CalcDate('<-6M>', CurrentMonthStart));
    end;

    local procedure SetDocumentCounts()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        ServiceInvoiceHeader: Record "Service Invoice Header";
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
    begin
        SalesInvoiceHeader.Reset();
        SalesInvoiceHeader.SetRange("Posting Date", 0D, DeleteThroughDate);
        SalesInvoiceHeader.ReadIsolation(IsolationLevel::ReadUncommitted);
        SalesInvoiceProgress[ProgressField::RowsToScan] := SalesInvoiceHeader.Count();

        SalesCrMemoHeader.Reset();
        SalesCrMemoHeader.SetRange("Posting Date", 0D, DeleteThroughDate);
        SalesCrMemoHeader.ReadIsolation(IsolationLevel::ReadUncommitted);
        SalesCrMemoProgress[ProgressField::RowsToScan] := SalesCrMemoHeader.Count();

        ServiceInvoiceHeader.Reset();
        ServiceInvoiceHeader.SetRange("Posting Date", 0D, DeleteThroughDate);
        ServiceInvoiceHeader.ReadIsolation(IsolationLevel::ReadUncommitted);
        ServiceInvoiceProgress[ProgressField::RowsToScan] := ServiceInvoiceHeader.Count();

        ServiceCrMemoHeader.Reset();
        ServiceCrMemoHeader.SetRange("Posting Date", 0D, DeleteThroughDate);
        ServiceCrMemoHeader.ReadIsolation(IsolationLevel::ReadUncommitted);
        ServiceCrMemoProgress[ProgressField::RowsToScan] := ServiceCrMemoHeader.Count();
    end;

    local procedure CountSalesInvoiceXml()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
    begin
        SalesInvoiceHeader.Reset();
        SalesInvoiceHeader.SetRange("Posting Date", 0D, DeleteThroughDate);
        SalesInvoiceHeader.ReadIsolation(IsolationLevel::ReadUncommitted);
        SalesInvoiceProgress[ProgressField::RowsScanned] := 0;
        SalesInvoiceProgress[ProgressField::XmlTotal] := 0;
        SalesInvoiceProgress[ProgressField::XmlDeleted] := 0;

        if SalesInvoiceHeader.FindSet() then
            repeat
                if SalesInvoiceHeader."EOS EDoc. XML File".HasValue() then
                    SalesInvoiceProgress[ProgressField::XmlTotal] += 1;

                SalesInvoiceProgress[ProgressField::RowsScanned] += 1;
                UpdateCountProgress(1, 2, SalesInvoiceProgress[ProgressField::RowsScanned], SalesInvoiceProgress[ProgressField::RowsToScan]);
            until SalesInvoiceHeader.Next() = 0;

        SalesInvoiceProgress[ProgressField::XmlRemaining] := SalesInvoiceProgress[ProgressField::XmlTotal];
    end;

    local procedure CountSalesCrMemoXml()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
    begin
        SalesCrMemoHeader.Reset();
        SalesCrMemoHeader.SetRange("Posting Date", 0D, DeleteThroughDate);
        SalesCrMemoHeader.ReadIsolation(IsolationLevel::ReadUncommitted);
        SalesCrMemoProgress[ProgressField::RowsScanned] := 0;
        SalesCrMemoProgress[ProgressField::XmlTotal] := 0;
        SalesCrMemoProgress[ProgressField::XmlDeleted] := 0;

        if SalesCrMemoHeader.FindSet() then
            repeat
                if SalesCrMemoHeader."EOS EDoc. XML File".HasValue() then
                    SalesCrMemoProgress[ProgressField::XmlTotal] += 1;

                SalesCrMemoProgress[ProgressField::RowsScanned] += 1;
                UpdateCountProgress(3, 4, SalesCrMemoProgress[ProgressField::RowsScanned], SalesCrMemoProgress[ProgressField::RowsToScan]);
            until SalesCrMemoHeader.Next() = 0;

        SalesCrMemoProgress[ProgressField::XmlRemaining] := SalesCrMemoProgress[ProgressField::XmlTotal];
    end;

    local procedure CountServiceInvoiceXml()
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
    begin
        ServiceInvoiceHeader.Reset();
        ServiceInvoiceHeader.SetRange("Posting Date", 0D, DeleteThroughDate);
        ServiceInvoiceHeader.ReadIsolation(IsolationLevel::ReadUncommitted);
        ServiceInvoiceProgress[ProgressField::RowsScanned] := 0;
        ServiceInvoiceProgress[ProgressField::XmlTotal] := 0;
        ServiceInvoiceProgress[ProgressField::XmlDeleted] := 0;

        if ServiceInvoiceHeader.FindSet() then
            repeat
                if ServiceInvoiceHeader."EOS EDoc. XML File".HasValue() then
                    ServiceInvoiceProgress[ProgressField::XmlTotal] += 1;

                ServiceInvoiceProgress[ProgressField::RowsScanned] += 1;
                UpdateCountProgress(5, 6, ServiceInvoiceProgress[ProgressField::RowsScanned], ServiceInvoiceProgress[ProgressField::RowsToScan]);
            until ServiceInvoiceHeader.Next() = 0;

        ServiceInvoiceProgress[ProgressField::XmlRemaining] := ServiceInvoiceProgress[ProgressField::XmlTotal];
    end;

    local procedure CountServiceCrMemoXml()
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
    begin
        ServiceCrMemoHeader.Reset();
        ServiceCrMemoHeader.SetRange("Posting Date", 0D, DeleteThroughDate);
        ServiceCrMemoHeader.ReadIsolation(IsolationLevel::ReadUncommitted);
        ServiceCrMemoProgress[ProgressField::RowsScanned] := 0;
        ServiceCrMemoProgress[ProgressField::XmlTotal] := 0;
        ServiceCrMemoProgress[ProgressField::XmlDeleted] := 0;

        if ServiceCrMemoHeader.FindSet() then
            repeat
                if ServiceCrMemoHeader."EOS EDoc. XML File".HasValue() then
                    ServiceCrMemoProgress[ProgressField::XmlTotal] += 1;

                ServiceCrMemoProgress[ProgressField::RowsScanned] += 1;
                UpdateCountProgress(7, 8, ServiceCrMemoProgress[ProgressField::RowsScanned], ServiceCrMemoProgress[ProgressField::RowsToScan]);
            until ServiceCrMemoHeader.Next() = 0;

        ServiceCrMemoProgress[ProgressField::XmlRemaining] := ServiceCrMemoProgress[ProgressField::XmlTotal];
    end;

    local procedure CleanSalesInvoiceXml()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
    begin
        SalesInvoiceHeader.Reset();
        SalesInvoiceHeader.SetRange("Posting Date", 0D, DeleteThroughDate);
        SalesInvoiceHeader.ReadIsolation(IsolationLevel::UpdLock);
        if SalesInvoiceHeader.FindSet() then
            repeat
                if SalesInvoiceHeader."EOS EDoc. XML File".HasValue() then begin
                    SalesInvoiceHeader.CalcFields("EOS EDoc. XML File");
                    Clear(SalesInvoiceHeader."EOS EDoc. XML File");
                    SalesInvoiceHeader.Modify();
                    Commit();
                    SalesInvoiceProgress[ProgressField::XmlDeleted] += 1;

                    if SalesInvoiceProgress[ProgressField::XmlRemaining] > 0 then
                        SalesInvoiceProgress[ProgressField::XmlRemaining] -= 1;
                    UpdateCleanupProgress(1, 2, SalesInvoiceProgress[ProgressField::XmlRemaining], SalesInvoiceProgress[ProgressField::XmlTotal]);
                end;
            until SalesInvoiceHeader.Next() = 0;

        SalesInvoiceProgress[ProgressField::XmlRemaining] := 0;
        UpdateCleanupProgress(1, 2, SalesInvoiceProgress[ProgressField::XmlRemaining], SalesInvoiceProgress[ProgressField::XmlTotal]);
    end;

    local procedure CleanSalesCrMemoXml()
    var
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
    begin
        SalesCrMemoHeader.Reset();
        SalesCrMemoHeader.SetRange("Posting Date", 0D, DeleteThroughDate);
        SalesCrMemoHeader.ReadIsolation(IsolationLevel::UpdLock);
        if SalesCrMemoHeader.FindSet() then
            repeat
                if SalesCrMemoHeader."EOS EDoc. XML File".HasValue() then begin
                    SalesCrMemoHeader.CalcFields("EOS EDoc. XML File");
                    Clear(SalesCrMemoHeader."EOS EDoc. XML File");
                    SalesCrMemoHeader.Modify();
                    Commit();
                    SalesCrMemoProgress[ProgressField::XmlDeleted] += 1;

                    if SalesCrMemoProgress[ProgressField::XmlRemaining] > 0 then
                        SalesCrMemoProgress[ProgressField::XmlRemaining] -= 1;
                    UpdateCleanupProgress(3, 4, SalesCrMemoProgress[ProgressField::XmlRemaining], SalesCrMemoProgress[ProgressField::XmlTotal]);
                end;
            until SalesCrMemoHeader.Next() = 0;

        SalesCrMemoProgress[ProgressField::XmlRemaining] := 0;
        UpdateCleanupProgress(3, 4, SalesCrMemoProgress[ProgressField::XmlRemaining], SalesCrMemoProgress[ProgressField::XmlTotal]);
    end;

    local procedure CleanServiceInvoiceXml()
    var
        ServiceInvoiceHeader: Record "Service Invoice Header";
    begin
        ServiceInvoiceHeader.Reset();
        ServiceInvoiceHeader.SetRange("Posting Date", 0D, DeleteThroughDate);
        ServiceInvoiceHeader.ReadIsolation(IsolationLevel::UpdLock);
        if ServiceInvoiceHeader.FindSet() then
            repeat
                if ServiceInvoiceHeader."EOS EDoc. XML File".HasValue() then begin
                    ServiceInvoiceHeader.CalcFields("EOS EDoc. XML File");
                    Clear(ServiceInvoiceHeader."EOS EDoc. XML File");
                    ServiceInvoiceHeader.Modify();
                    Commit();
                    ServiceInvoiceProgress[ProgressField::XmlDeleted] += 1;

                    if ServiceInvoiceProgress[ProgressField::XmlRemaining] > 0 then
                        ServiceInvoiceProgress[ProgressField::XmlRemaining] -= 1;
                    UpdateCleanupProgress(5, 6, ServiceInvoiceProgress[ProgressField::XmlRemaining], ServiceInvoiceProgress[ProgressField::XmlTotal]);
                end;
            until ServiceInvoiceHeader.Next() = 0;

        ServiceInvoiceProgress[ProgressField::XmlRemaining] := 0;
        UpdateCleanupProgress(5, 6, ServiceInvoiceProgress[ProgressField::XmlRemaining], ServiceInvoiceProgress[ProgressField::XmlTotal]);
    end;

    local procedure CleanServiceCrMemoXml()
    var
        ServiceCrMemoHeader: Record "Service Cr.Memo Header";
    begin
        ServiceCrMemoHeader.Reset();
        ServiceCrMemoHeader.SetRange("Posting Date", 0D, DeleteThroughDate);
        ServiceCrMemoHeader.ReadIsolation(IsolationLevel::UpdLock);
        if ServiceCrMemoHeader.FindSet() then
            repeat
                if ServiceCrMemoHeader."EOS EDoc. XML File".HasValue() then begin
                    ServiceCrMemoHeader.CalcFields("EOS EDoc. XML File");
                    Clear(ServiceCrMemoHeader."EOS EDoc. XML File");
                    ServiceCrMemoHeader.Modify();
                    Commit();
                    ServiceCrMemoProgress[ProgressField::XmlDeleted] += 1;

                    if ServiceCrMemoProgress[ProgressField::XmlRemaining] > 0 then
                        ServiceCrMemoProgress[ProgressField::XmlRemaining] -= 1;
                    UpdateCleanupProgress(7, 8, ServiceCrMemoProgress[ProgressField::XmlRemaining], ServiceCrMemoProgress[ProgressField::XmlTotal]);
                end;
            until ServiceCrMemoHeader.Next() = 0;

        ServiceCrMemoProgress[ProgressField::XmlRemaining] := 0;
        UpdateCleanupProgress(7, 8, ServiceCrMemoProgress[ProgressField::XmlRemaining], ServiceCrMemoProgress[ProgressField::XmlTotal]);
    end;

    local procedure UpdateCountProgress(CountFieldNo: Integer; ProgressFieldNo: Integer; ProcessedCount: Integer; TotalCount: Integer)
    var
        ProgressPercent: Integer;
    begin
        if TotalCount = 0 then
            ProgressPercent := 100
        else begin
            ProgressPercent := (ProcessedCount * 100) div TotalCount;
            if ProgressPercent > 100 then
                ProgressPercent := 100;
        end;

        UpdateProgressFields(CountFieldNo, ProgressFieldNo, ProcessedCount, ProgressPercent);
    end;

    local procedure UpdateCleanupProgress(CountFieldNo: Integer; ProgressFieldNo: Integer; RemainingCount: Integer; TotalCount: Integer)
    var
        ProgressPercent: Integer;
    begin
        if TotalCount = 0 then
            ProgressPercent := 100
        else
            ProgressPercent := ((TotalCount - RemainingCount) * 100) div TotalCount;

        if ProgressPercent < 0 then
            ProgressPercent := 0;
        if ProgressPercent > 100 then
            ProgressPercent := 100;

        UpdateProgressFields(CountFieldNo, ProgressFieldNo, RemainingCount, ProgressPercent);
    end;

    local procedure UpdateProgressFields(CountFieldNo: Integer; ProgressFieldNo: Integer; CountValue: Integer; ProgressPercent: Integer)
    begin
        if not GuiAllowed() then
            exit;

        ProgressDialog.Update(CountFieldNo, CountValue);
        ProgressDialog.Update(ProgressFieldNo, ProgressPercent);
    end;
}