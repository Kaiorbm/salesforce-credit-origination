import { LightningElement, api, wire } from "lwc";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import { NavigationMixin } from "lightning/navigation";
import getSimulationParameters from "@salesforce/apex/LoanSimulatorController.getSimulationParameters";
import createDraftApplication from "@salesforce/apex/LoanSimulatorController.createDraftApplication";
import {
  calculateSchedule,
  validate,
  METHOD_PRICE,
  METHOD_SAC
} from "c/amortization";

const COLUMNS = [
  {
    label: "#",
    fieldName: "installmentNumber",
    type: "number",
    initialWidth: 60
  },
  { label: "Payment", fieldName: "payment", type: "currency" },
  { label: "Principal", fieldName: "principal", type: "currency" },
  { label: "Interest", fieldName: "interest", type: "currency" },
  { label: "Balance", fieldName: "balance", type: "currency" }
];

/**
 * Loan simulator.
 * - @wire loads product limits (cacheable Apex) once; LDS caches them.
 * - The schedule is computed client-side (instant feedback, no server trips).
 * - Saving is imperative Apex (DML is never cacheable).
 */
export default class LoanSimulator extends NavigationMixin(LightningElement) {
  /** Customer__c id when placed on a record page. */
  @api recordId;

  amount = 10000;
  termMonths = 12;
  monthlyRate;
  method = METHOD_PRICE;
  params = {};
  errorMessage;
  isLoading = true;
  isSaving = false;

  columns = COLUMNS;
  methodOptions = [
    { label: "Price (fixed)", value: METHOD_PRICE },
    { label: "SAC (decreasing)", value: METHOD_SAC }
  ];

  @wire(getSimulationParameters)
  wiredParameters({ data, error }) {
    if (data) {
      this.params = data;
      if (this.monthlyRate === undefined) {
        this.monthlyRate = data.defaultMonthlyRate;
      }
      this.errorMessage = undefined;
      this.isLoading = false;
    } else if (error) {
      this.errorMessage = reduceError(error);
      this.isLoading = false;
    }
  }

  get inputErrors() {
    const errors = validate(
      Number(this.amount),
      Number(this.termMonths),
      Number(this.monthlyRate),
      this.method
    );
    const { minAmount, maxAmount, minTermMonths, maxTermMonths } = this.params;
    if (
      minAmount !== undefined &&
      (this.amount < minAmount || this.amount > maxAmount)
    ) {
      errors.push(`Amount must be between ${minAmount} and ${maxAmount}.`);
    }
    if (
      minTermMonths !== undefined &&
      (this.termMonths < minTermMonths || this.termMonths > maxTermMonths)
    ) {
      errors.push(
        `Term must be between ${minTermMonths} and ${maxTermMonths} months.`
      );
    }
    return errors;
  }

  get schedule() {
    if (this.monthlyRate === undefined || this.inputErrors.length) {
      return undefined;
    }
    return calculateSchedule(
      Number(this.amount),
      Number(this.termMonths),
      Number(this.monthlyRate),
      this.method
    );
  }

  get hasSchedule() {
    return this.schedule !== undefined;
  }

  get firstPayment() {
    return this.schedule ? this.schedule.rows[0].payment : undefined;
  }

  get isSaveDisabled() {
    return !this.recordId || !this.hasSchedule || this.isSaving;
  }

  handleChange(event) {
    const { name } = event.target;
    const value = event.detail.value;
    this[name] =
      name === "method"
        ? value
        : value === "" || value === null
          ? undefined
          : Number(value);
    this.errorMessage = undefined;
  }

  async handleSave() {
    this.isSaving = true;
    this.errorMessage = undefined;
    try {
      const applicationId = await createDraftApplication({
        customerId: this.recordId,
        amount: this.amount,
        termMonths: this.termMonths,
        monthlyRate: this.monthlyRate,
        method: this.method
      });
      this.dispatchEvent(
        new ShowToastEvent({
          title: "Application saved",
          message: "Draft loan application created.",
          variant: "success"
        })
      );
      this[NavigationMixin.Navigate]({
        type: "standard__recordPage",
        attributes: {
          recordId: applicationId,
          objectApiName: "Loan_Application__c",
          actionName: "view"
        }
      });
    } catch (error) {
      this.errorMessage = reduceError(error);
    } finally {
      this.isSaving = false;
    }
  }
}

/**
 * Normalizes the different error shapes returned by Apex/LDS into one message.
 * @param {*} error
 * @returns {string}
 */
export function reduceError(error) {
  if (!error) {
    return "Unknown error";
  }
  if (Array.isArray(error.body)) {
    return error.body.map((entry) => entry.message).join(", ");
  }
  if (error.body && typeof error.body.message === "string") {
    return error.body.message;
  }
  if (typeof error.message === "string") {
    return error.message;
  }
  return "Unknown error";
}
