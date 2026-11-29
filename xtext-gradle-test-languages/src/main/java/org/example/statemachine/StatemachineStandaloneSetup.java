package org.example.statemachine;

/**
 * Sets up the language to run without the Equinox extension registry.
 */
public class StatemachineStandaloneSetup extends StatemachineStandaloneSetupGenerated {

	public static void doSetup() {
		new StatemachineStandaloneSetup().createInjectorAndDoEMFRegistration();
	}
}
