package org.example.domainmodel;

/**
 * Sets up the language to run without the Equinox extension registry.
 */
public class DomainmodelStandaloneSetup extends DomainmodelStandaloneSetupGenerated {

	public static void doSetup() {
		new DomainmodelStandaloneSetup().createInjectorAndDoEMFRegistration();
	}
}
