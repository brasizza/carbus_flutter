allprojects {
    repositories {
        google()
        mavenCentral()
        // jconfig-carbus. The plugin adds this repository itself; an app that uses
        // dependencyResolutionManagement with FAIL_ON_PROJECT_REPOS declares it there.
        maven("https://jitpack.io") {
            content { includeGroup("com.github.filpgame.jconfig-carbus") }
        }
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
