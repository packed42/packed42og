
allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

// Set build directory for all projects
val newBuildDir = file("${rootDir}/../build")
rootProject.layout.buildDirectory.set(newBuildDir)

subprojects {
    project.layout.buildDirectory.set(file("${newBuildDir.absolutePath}/${project.name}"))
}

// Make subprojects depend on app project
subprojects {
    project.evaluationDependsOn(":app")
}

// Clean task - Kotlin DSL syntax
tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}