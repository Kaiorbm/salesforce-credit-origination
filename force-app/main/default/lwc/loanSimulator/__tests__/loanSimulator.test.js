import { createElement } from "@lwc/engine-dom";
import LoanSimulator, { reduceError } from "c/loanSimulator";
import getSimulationParameters from "@salesforce/apex/LoanSimulatorController.getSimulationParameters";
import createDraftApplication from "@salesforce/apex/LoanSimulatorController.createDraftApplication";

jest.mock(
  "@salesforce/apex/LoanSimulatorController.getSimulationParameters",
  () => {
    const { createApexTestWireAdapter } = require("@salesforce/sfdx-lwc-jest");
    return { default: createApexTestWireAdapter(jest.fn()) };
  },
  { virtual: true }
);
jest.mock(
  "@salesforce/apex/LoanSimulatorController.createDraftApplication",
  () => ({ default: jest.fn() }),
  { virtual: true }
);

const PARAMS = {
  minAmount: 1000,
  maxAmount: 500000,
  minTermMonths: 6,
  maxTermMonths: 120,
  defaultMonthlyRate: 2
};
const CUSTOMER_ID = "a01000000000001AAA";

const SHOW_TOAST_EVENT = "lightning__showtoast";

// Lets pending promises (wire emit, imperative Apex) settle before asserting.
// eslint-disable-next-line @lwc/lwc/no-async-operation
const flushPromises = () => new Promise((resolve) => setTimeout(resolve, 0));

function createComponent(recordId = CUSTOMER_ID) {
  const element = createElement("c-loan-simulator", { is: LoanSimulator });
  element.recordId = recordId;
  document.body.appendChild(element);
  return element;
}

function changeInput(element, name, value) {
  const input = element.shadowRoot.querySelector(`[data-id="${name}"]`);
  input.value = value;
  input.dispatchEvent(new CustomEvent("change", { detail: { value } }));
}

describe("c-loan-simulator", () => {
  afterEach(() => {
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
    jest.clearAllMocks();
  });

  it("renders the PRICE schedule after parameters load", async () => {
    const element = createComponent();
    getSimulationParameters.emit(PARAMS);
    await flushPromises();

    const table = element.shadowRoot.querySelector("lightning-datatable");
    expect(table.data).toHaveLength(12);
    expect(table.data[0].payment).toBe(945.6);
    const summary = element.shadowRoot.querySelector('[data-id="summary"]');
    expect(summary.getAttribute("aria-live")).toBe("polite");
  });

  it("recalculates when switching to SAC", async () => {
    const element = createComponent();
    getSimulationParameters.emit(PARAMS);
    await flushPromises();

    changeInput(element, "method", "SAC");
    await flushPromises();

    const table = element.shadowRoot.querySelector("lightning-datatable");
    expect(table.data[0].payment).toBe(1033.33);
    expect(table.data[11].payment).toBe(850.04);
  });

  it("hides the schedule and disables save when the amount is out of range", async () => {
    const element = createComponent();
    getSimulationParameters.emit(PARAMS);
    await flushPromises();

    changeInput(element, "amount", 10);
    await flushPromises();

    expect(element.shadowRoot.querySelector("lightning-datatable")).toBeNull();
    expect(element.shadowRoot.querySelector('[data-id="save"]').disabled).toBe(
      true
    );
  });

  it("shows an accessible error when parameters fail to load", async () => {
    const element = createComponent();
    getSimulationParameters.error({
      message: "Simulation parameters are unavailable."
    });
    await flushPromises();

    const alert = element.shadowRoot.querySelector('[data-id="error"]');
    expect(alert.getAttribute("role")).toBe("alert");
    expect(alert.textContent).toContain(
      "Simulation parameters are unavailable."
    );
  });

  it("saves a draft application and shows a success toast", async () => {
    createDraftApplication.mockResolvedValue("a02000000000001AAA");
    const element = createComponent();
    const toastHandler = jest.fn();
    element.addEventListener(SHOW_TOAST_EVENT, toastHandler);
    getSimulationParameters.emit(PARAMS);
    await flushPromises();

    element.shadowRoot.querySelector('[data-id="save"]').click();
    await flushPromises();

    expect(createDraftApplication).toHaveBeenCalledWith({
      customerId: CUSTOMER_ID,
      amount: 10000,
      termMonths: 12,
      monthlyRate: 2,
      method: "PRICE"
    });
    expect(toastHandler).toHaveBeenCalledTimes(1);
    expect(toastHandler.mock.calls[0][0].detail.variant).toBe("success");
  });

  it("shows the server message when saving fails", async () => {
    createDraftApplication.mockRejectedValue({
      body: { message: "Amount must be between 1000 and 500000." }
    });
    const element = createComponent();
    getSimulationParameters.emit(PARAMS);
    await flushPromises();

    element.shadowRoot.querySelector('[data-id="save"]').click();
    await flushPromises();

    expect(
      element.shadowRoot.querySelector('[data-id="error"]').textContent
    ).toContain("Amount must be between");
  });

  it("disables save outside a record page", async () => {
    const element = createComponent(null);
    getSimulationParameters.emit(PARAMS);
    await flushPromises();
    expect(element.shadowRoot.querySelector('[data-id="save"]').disabled).toBe(
      true
    );
  });

  it("normalizes error shapes", () => {
    expect(reduceError(undefined)).toBe("Unknown error");
    expect(reduceError({ body: [{ message: "a" }, { message: "b" }] })).toBe(
      "a, b"
    );
    expect(reduceError({ body: { message: "server" } })).toBe("server");
    expect(reduceError(new Error("client"))).toBe("client");
    expect(reduceError({})).toBe("Unknown error");
  });
});
